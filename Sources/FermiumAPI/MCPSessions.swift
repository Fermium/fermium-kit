#if os(macOS)
import FermiumCore
import Foundation
import MCP

actor MCPSessions {
    private struct Session {
        let server: Server
        let transport: StatefulHTTPServerTransport
        var lastUsed: Date
    }

    private struct FixedSessionID: SessionIDGenerator {
        let id: String
        func generateSessionID() -> String { id }
    }

    private let configuration: MCPConfiguration
    private let identity: AppIdentity
    private let state: APIServerState
    private var sessions: [String: Session] = [:]
    private var reaper: Task<Void, Never>?

    init(configuration: MCPConfiguration, identity: AppIdentity, state: APIServerState) {
        self.configuration = configuration
        self.identity = identity
        self.state = state
    }

    func handle(_ r: APIRequest) async -> APIReply {
        if reaper == nil { reaper = Task { [weak self] in await self?.reapLoop() } }
        let request = HTTPRequest(method: r.method, headers: r.headers, body: r.body.isEmpty ? nil : r.body, path: r.path)
        let sessionID = request.header(HTTPHeaderName.sessionID)

        if let sessionID, var session = sessions[sessionID] {
            session.lastUsed = Date()
            sessions[sessionID] = session
            let response = await session.transport.handleRequest(request)
            sessions[sessionID]?.lastUsed = Date()
            if r.method == "DELETE" && response.statusCode == 200 {
                sessions.removeValue(forKey: sessionID)
                await session.server.stop()
                AppLog.info("api", "MCP session ended: \(sessionID)")
            }
            return Self.reply(response)
        }
        if r.method == "POST", Self.isInitialize(r.body) {
            return await createSession(request)
        }
        if sessionID != nil {
            return Self.reply(.error(statusCode: 404, .invalidRequest("Not Found: Session not found or expired")))
        }
        return Self.reply(.error(statusCode: 400, .invalidRequest("Bad Request: Missing \(HTTPHeaderName.sessionID) header")))
    }

    func closeAll() async {
        reaper?.cancel()
        reaper = nil
        for (_, s) in sessions {
            await s.transport.disconnect()
            await s.server.stop()
        }
        sessions.removeAll()
    }

    private func createSession(_ request: HTTPRequest) async -> APIReply {
        let id = UUID().uuidString
        let origin: OriginValidator = configuration.originPolicy == .allowLoopback ? .localhost(port: state.snapshot.port) : .disabled
        let transport = StatefulHTTPServerTransport(
            sessionIDGenerator: FixedSessionID(id: id),
            validationPipeline: StandardValidationPipeline(validators: [
                origin,
                AcceptHeaderValidator(mode: .sseRequired),
                ContentTypeValidator(),
                ProtocolVersionValidator(),
                SessionValidator(),
            ])
        )
        do {
            let server = await Self.makeServer(configuration, identity: identity)
            try await server.start(transport: transport)
            sessions[id] = Session(server: server, transport: transport, lastUsed: Date())
            let response = await transport.handleRequest(request)
            if case .error = response {
                sessions.removeValue(forKey: id)
                await transport.disconnect()
                await server.stop()
            } else {
                AppLog.info("api", "MCP session started: \(id)")
            }
            return Self.reply(response)
        } catch {
            await transport.disconnect()
            return Self.reply(.error(statusCode: 500, .internalError("Couldn't start session: \(error.localizedDescription)")))
        }
    }

    private func reapLoop() async {
        let interval = max(0.05, min(60, configuration.idleTimeout / 2))
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(interval))
            let now = Date()
            for (id, s) in sessions where now.timeIntervalSince(s.lastUsed) > configuration.idleTimeout {
                sessions.removeValue(forKey: id)
                await s.transport.disconnect()
                await s.server.stop()
                AppLog.info("api", "MCP session expired: \(id)")
            }
        }
    }

    var sessionCount: Int { sessions.count }

    static func isInitialize(_ body: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return false }
        return object["method"] as? String == "initialize" && object["id"] != nil
    }

    static func reply(_ response: HTTPResponse) -> APIReply {
        let headers = response.headers.map { ($0.key, $0.value) }
        if case .stream(let stream, _) = response {
            return APIReply(status: response.statusCode, headers: headers, stream: stream)
        }
        var reply = APIReply(status: response.statusCode, headers: headers, body: response.bodyData ?? Data())
        if response.statusCode >= 400 { reply.errorCode = "mcp" }
        return reply
    }

    private static func makeServer(_ configuration: MCPConfiguration, identity: AppIdentity) async -> Server {
        let server = Server(name: configuration.name, version: identity.version, title: identity.name, instructions: configuration.instructions,
                            capabilities: .init(tools: .init(listChanged: false)))
        let tools = configuration.tools
        let listed = tools.map { listing($0) }
        await server.withMethodHandler(ListTools.self) { _ in ListTools.Result(tools: listed) }
        await server.withMethodHandler(CallTool.self) { params in await call(params, tools: tools) }
        return server
    }

    private static func listing(_ tool: MCPTool) -> Tool {
        let schema = tool.inputSchema.json { $0 }.serialized()
        let value = (try? JSONDecoder().decode(MCP.Value.self, from: Data(schema.utf8))) ?? .object(["type": "object"])
        let hints = tool.annotations.map {
            Tool.Annotations(readOnlyHint: $0.readOnly, destructiveHint: $0.destructive, idempotentHint: $0.idempotent, openWorldHint: $0.openWorld)
        } ?? Tool.Annotations()
        return Tool(name: tool.name, title: tool.title, description: tool.description, inputSchema: value, annotations: hints)
    }

    private static func call(_ params: CallTool.Parameters, tools: [MCPTool]) async -> CallTool.Result {
        let started = ContinuousClock.now
        let result: CallTool.Result
        do {
            guard let tool = tools.first(where: { $0.name == params.name }) else {
                throw APIError.notFound(wire("No tool named \(params.name)"), code: "no_tool")
            }
            let arguments = JSONValue.object((params.arguments ?? [:]).sorted { $0.key < $1.key }.map { ($0.key, JSONValue($0.value)) })
            result = content(try await tool.call(arguments))
        } catch let e as APIError {
            result = content(.error("\(e.message) (\(e.code))"))
        } catch {
            result = content(.error("\(error)"))
        }
        let ms = (ContinuousClock.now - started).components
        let elapsed = Int(ms.seconds * 1000 + ms.attoseconds / 1_000_000_000_000_000)
        AppLog.info("api", "MCP tool \(params.name) \(result.isError == true ? "failed" : "ok") \(elapsed) ms")
        return result
    }

    private static func content(_ result: MCPToolResult) -> CallTool.Result {
        let parts = result.parts.map { part -> Tool.Content in
            switch part {
            case .text(let text): .text(text: text, annotations: nil, _meta: nil)
            case .png(let data): .image(data: data.base64EncodedString(), mimeType: "image/png", annotations: nil, _meta: nil)
            }
        }
        return CallTool.Result(content: parts, isError: result.isError ? true : nil)
    }
}

extension JSONValue {
    init(_ value: MCP.Value) {
        switch value {
        case .null: self = .null
        case .bool(let b): self = .bool(b)
        case .int(let n): self = .number(Double(n))
        case .double(let d): self = .number(d)
        case .string(let s): self = .string(s)
        case .data(_, let data): self = .string(data.base64EncodedString())
        case .array(let items): self = .array(items.map { JSONValue($0) })
        case .object(let pairs): self = .object(pairs.sorted { $0.key < $1.key }.map { ($0.key, JSONValue($0.value)) })
        }
    }
}
#endif
