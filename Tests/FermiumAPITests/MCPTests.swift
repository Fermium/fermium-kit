import FermiumAPI
import FermiumCore
import Foundation
import Testing

enum MCPSample {
    static let instructions = """
    Peel Good Inc. prints shipping labels on this Mac's label printer. Every page of every file becomes one label. \
    Use preview_label to check the result and whether barcodes still scan before printing. \
    Prints go through the app's rules and show on screen like a dropped file: a short countdown the user can cancel, \
    or a preview that waits for Print when the user asked for that. A print call returns when the job ends \
    (printed, cancelled or failed) or after 120 seconds with status waiting; list_jobs shows how it ended. \
    Send files as content_base64. Paths on this Mac, the clipboard and reprinting need the user to turn on \
    "Let MCP print files from this Mac"; changing settings and rules needs "Let MCP change settings". \
    Both are in Peel Good Inc. Settings > API. Tools that need a permission say so in their error.
    """

    static let echo = MCPTool(
        name: "echo", title: "Echo", description: "Returns the text it is given.",
        inputSchema: .object([Field("text", .string("What to repeat"), required: true), Field("times", .integer("How many times", min: 1, max: 5))]),
        annotations: MCPToolAnnotations(readOnly: true, openWorld: false)
    ) { arguments in
        .text("echo: \(arguments["text"]?.stringValue ?? "")")
    }

    static let image = MCPTool(name: "make_image", title: "Make image", description: "Returns a PNG with a caption.") { _ in
        .image(Data(SampleAPI.pngSignature), caption: "a picture")
    }

    static let failing = MCPTool(name: "fail", title: "Fail", description: "Always fails.") { _ in
        throw APIError.badRequest(wire("Nothing to do"), code: "nothing")
    }

    static let sleeper = MCPTool(name: "sleep", title: "Sleep", description: "Waits three seconds.") { _ in
        try await Task.sleep(for: .seconds(3))
        return .text("rested")
    }

    static func configuration(tools: [MCPTool] = [echo, image, failing], originPolicy: RequestGuard.OriginPolicy = .allowLoopback,
                              idleTimeout: TimeInterval = 3600) -> MCPConfiguration {
        MCPConfiguration(name: "peel-good", instructions: instructions, tools: tools, originPolicy: originPolicy, idleTimeout: idleTimeout)
    }

    static func wire(_ message: String) -> String { message + "." }
}

struct MCPClient {
    static let protocolVersion = "2025-06-18"
    let h: Harness
    var sessionID: String?
    private var nextID = 1

    init(_ h: Harness) { self.h = h }

    func request(_ method: String, _ body: String?, headers: [(String, String)] = [], session: String? = nil) -> RawRequest {
        var all: [(String, String)] = [("Accept", "application/json, text/event-stream")]
        if body != nil { all.append(("Content-Type", "application/json")) }
        if let id = session ?? sessionID { all.append(("Mcp-Session-Id", id)) }
        if sessionID != nil || session != nil { all.append(("MCP-Protocol-Version", Self.protocolVersion)) }
        return RawRequest(method: method, path: "/mcp", headers: h.auth(all + headers), body: body.map { Data($0.utf8) })
    }

    static func json(_ object: [String: Any]) -> String {
        String(decoding: (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data(), as: UTF8.self)
    }

    static var initializeBody: String {
        json(["jsonrpc": "2.0", "id": 1, "method": "initialize",
              "params": ["protocolVersion": protocolVersion, "capabilities": [String: Any](), "clientInfo": ["name": "golden", "version": "1"]] as [String: Any]])
    }

    @discardableResult
    func send(_ name: String?, _ request: RawRequest, mode: ReadMode = .firstEvent) async throws -> RawResponse {
        if let name { return try await h.matches(name, request, mode: mode) }
        return await h.exchange(request, mode: mode)
    }

    @discardableResult
    mutating func initialize(golden name: String? = nil) async throws -> RawResponse {
        nextID = 2
        let response = try await send(name, request("POST", Self.initializeBody))
        sessionID = response.header("Mcp-Session-Id")
        return response
    }

    @discardableResult
    func notify(_ method: String, golden name: String? = nil) async throws -> RawResponse {
        try await send(name, request("POST", Self.json(["jsonrpc": "2.0", "method": method])))
    }

    @discardableResult
    mutating func rpc(_ method: String, _ params: [String: Any]? = nil, golden name: String? = nil) async throws -> RawResponse {
        var object: [String: Any] = ["jsonrpc": "2.0", "id": nextID, "method": method]
        if let params { object["params"] = params }
        nextID += 1
        return try await send(name, request("POST", Self.json(object)))
    }

    mutating func call(_ tool: String, _ arguments: [String: Any] = [:]) async throws -> ToolReply {
        ToolReply(response: try await rpc("tools/call", ["name": tool, "arguments": arguments]))
    }

    mutating func open() async throws {
        try await initialize()
        try await notify("notifications/initialized")
    }
}

struct ToolReply {
    let response: RawResponse

    var json: [String: Any]? {
        if let object = try? JSONSerialization.jsonObject(with: response.body) as? [String: Any] { return object }
        for line in response.text.split(separator: "\n") where line.hasPrefix("data:") {
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] { return object }
        }
        return nil
    }

    var result: [String: Any]? { json?["result"] as? [String: Any] }
    var isError: Bool { (result?["isError"] as? Bool) == true }
    var content: [[String: Any]] { result?["content"] as? [[String: Any]] ?? [] }
    var text: String { content.compactMap { $0["text"] as? String }.joined() }
}

private func runMCP(_ configuration: MCPConfiguration? = MCPSample.configuration(), _ body: (Harness) async throws -> Void) async throws {
    let h = try Harness(mcp: configuration)
    try await h.server.start()
    do {
        try await body(h)
    } catch {
        await h.stop()
        throw error
    }
    await h.stop()
}

@Suite(.serialized) struct MCPSessionTests {
    @Test func sessionLifecycle() async throws {
        try await runMCP { h in
            var mcp = MCPClient(h)
            let initialize = try await mcp.initialize(golden: "mcp-initialize")
            #expect(initialize.status == 200)
            #expect(initialize.header("Content-Type") == "text/event-stream")
            #expect(UUID(uuidString: mcp.sessionID ?? "") != nil)
            let info = (ToolReply(response: initialize).result?["serverInfo"]) as? [String: Any]
            #expect(info?["name"] as? String == "peel-good")
            #expect(info?["title"] as? String == "Peel Good Inc.")
            #expect(info?["version"] as? String == "1.0")

            #expect(try await mcp.notify("notifications/initialized", golden: "mcp-notifications-initialized").status == 202)
            #expect(try await mcp.rpc("ping", golden: "mcp-ping").status == 200)

            let list = ToolReply(response: try await mcp.rpc("tools/list"))
            let tools = list.result?["tools"] as? [[String: Any]]
            #expect(tools?.compactMap { $0["name"] as? String } == ["echo", "make_image", "fail"])
            let echo = tools?.first
            #expect(echo?["title"] as? String == "Echo")
            #expect(echo?["description"] as? String == "Returns the text it is given.")
            let schema = echo?["inputSchema"] as? [String: Any]
            #expect(schema?["type"] as? String == "object")
            #expect(schema?["required"] as? [String] == ["text"])
            let properties = schema?["properties"] as? [String: Any]
            #expect((properties?["text"] as? [String: Any])?["type"] as? String == "string")
            #expect((properties?["times"] as? [String: Any])?["maximum"] as? Int == 5)
            #expect((echo?["annotations"] as? [String: Any])?["readOnlyHint"] as? Bool == true)

            let unknown = ToolReply(response: try await mcp.rpc("nothing/here", golden: "mcp-unknown-method"))
            #expect(unknown.json?["error"] != nil)

            let stream = try await mcp.send("mcp-get-stream-open", mcp.request("GET", nil), mode: .headersOnly)
            #expect(stream.status == 200)
            #expect(stream.header("Content-Type") == "text/event-stream")
            let second = try await mcp.send("mcp-get-stream-second-refused", mcp.request("GET", nil), mode: .headersOnly)
            #expect(second.status == 409)

            let session = mcp.sessionID
            #expect(try await mcp.send("mcp-delete-session", mcp.request("DELETE", nil), mode: .toEnd).status == 200)
            let after = try await mcp.send("mcp-request-after-delete",
                                           mcp.request("POST", MCPClient.json(["jsonrpc": "2.0", "id": 9, "method": "ping"]), session: session))
            #expect(after.status == 404)
        }
    }

    @Test func sessionErrors() async throws {
        try await runMCP { h in
            let mcp = MCPClient(h)
            let ping = MCPClient.json(["jsonrpc": "2.0", "id": 1, "method": "ping"])
            let nobody = "00000000-0000-0000-0000-000000000000"
            #expect(try await mcp.send("mcp-unknown-session-id", mcp.request("POST", ping, session: nobody)).status == 404)
            #expect(try await mcp.send("mcp-missing-session-id", mcp.request("POST", ping)).status == 400)
            #expect(try await mcp.send("mcp-delete-unknown-session", mcp.request("DELETE", nil, session: nobody), mode: .toEnd).status == 404)
            #expect(try await mcp.send("mcp-get-without-session", mcp.request("GET", nil), mode: .headersOnly).status == 400)

            let body = Data(MCPClient.initializeBody.utf8)
            var r = try await mcp.send("mcp-initialize-missing-accept", RawRequest(method: "POST", path: "/mcp", headers: h.auth([("Content-Type", "application/json")]), body: body))
            #expect(r.status == 406)
            r = try await mcp.send("mcp-initialize-wrong-content-type", RawRequest(method: "POST", path: "/mcp", headers: h.auth([("Content-Type", "text/plain"), ("Accept", "application/json, text/event-stream")]), body: body))
            #expect(r.status == 415)
            r = try await mcp.send("mcp-initialize-bad-json", RawRequest(method: "POST", path: "/mcp", headers: h.auth([("Content-Type", "application/json"), ("Accept", "application/json, text/event-stream")]), body: Data("{not json".utf8)))
            #expect(r.status == 400)
            r = try await mcp.send("mcp-initialize-bad-protocol-version", RawRequest(method: "POST", path: "/mcp", headers: h.auth([("Content-Type", "application/json"), ("Accept", "application/json, text/event-stream"), ("MCP-Protocol-Version", "1999-01-01")]), body: body))
            #expect(r.status == 200)
        }
    }

    @Test func eachSessionIsSeparate() async throws {
        try await runMCP { h in
            var a = MCPClient(h)
            var b = MCPClient(h)
            try await a.open()
            try await b.open()
            #expect(a.sessionID != b.sessionID)
            #expect(try await a.send(nil, a.request("DELETE", nil), mode: .toEnd).status == 200)
            #expect(try await b.call("echo", ["text": "still here"]).text == "echo: still here")
            #expect(try await a.rpc("ping").status == 404)
        }
    }
}

@Suite(.serialized) struct MCPToolTests {
    @Test func textImageAndErrorTools() async throws {
        try await runMCP { h in
            var mcp = MCPClient(h)
            try await mcp.open()

            let echo = try await mcp.call("echo", ["text": "hello"])
            #expect(echo.response.status == 200)
            #expect(echo.content.count == 1)
            #expect(echo.content.first?["type"] as? String == "text")
            #expect(echo.text == "echo: hello")
            #expect(!echo.isError)

            let image = try await mcp.call("make_image")
            #expect(image.content.map { $0["type"] as? String } == ["text", "image"])
            #expect(image.text == "a picture")
            let picture = image.content[1]
            #expect(picture["mimeType"] as? String == "image/png")
            #expect(Array(Data(base64Encoded: picture["data"] as? String ?? "") ?? Data()) == SampleAPI.pngSignature)
            #expect(!image.isError)

            let failed = try await mcp.call("fail")
            #expect(failed.isError)
            #expect(failed.text == "Nothing to do. (nothing)")

            let unknown = try await mcp.call("nothing")
            #expect(unknown.isError)
            #expect(unknown.text == "No tool named nothing. (no_tool)")
        }
    }

    @Test func endpointsBecomeTools() {
        let endpoint = SampleAPI.description.endpoints[2]
        let tool = MCPTool.from(endpoint) { _ in .text("ok") }
        #expect(tool.name == "preview")
        #expect(tool.title == "Preview")
        #expect(tool.description == "A PNG named by the path")
        #expect(tool.annotations?.readOnly == true)
        guard case .object(let fields, _) = tool.inputSchema else {
            Issue.record("the schema is not an object")
            return
        }
        #expect(fields.map(\.name) == ["name"])
        #expect(fields.first?.required == true)
    }

    @Test func longToolCallsComplete() async throws {
        try await runMCP(MCPSample.configuration(tools: [MCPSample.sleeper])) { h in
            var mcp = MCPClient(h)
            try await mcp.open()
            let started = ContinuousClock.now
            let reply = try await mcp.call("sleep")
            #expect(ContinuousClock.now - started >= .seconds(3))
            #expect(reply.text == "rested")
            #expect(!reply.isError)
            #expect(try await mcp.rpc("ping").status == 200)
        }
    }

    @Test func defaultIdleTimeoutOutlastsLongCalls() {
        #expect(MCPSample.configuration().idleTimeout > 300)
    }
}

@Suite(.serialized) struct MCPGuardTests {
    @Test func tokenHostBodyAndMethodRefusals() async throws {
        try await runMCP { h in
            let ping = Data(MCPClient.json(["jsonrpc": "2.0", "id": 1, "method": "ping"]).utf8)
            var r = try await h.matches("guard-mcp-missing-token", RawRequest(method: "POST", path: "/mcp", headers: [("Content-Type", "application/json"), ("Accept", "application/json, text/event-stream")], body: ping))
            #expect(r.header("WWW-Authenticate") == "Bearer realm=\"Peel Good Inc.\"")
            r = try await h.matches("guard-mcp-wrong-token", RawRequest(method: "POST", path: "/mcp", headers: [("Authorization", "Bearer nope"), ("Content-Type", "application/json")], body: Data("{}".utf8)))
            #expect(r.status == 401)
            var host = RawRequest(method: "POST", path: "/mcp", headers: h.auth([("Content-Type", "application/json")]), body: Data("{}".utf8))
            host.host = "evil.example:\(h.port)"
            r = try await h.matches("guard-bad-host-mcp", host)
            #expect(r.status == 403)
            let huge = Data(repeating: 0x78, count: 64 * 1024 * 1024 + 1)
            r = try await h.matches("guard-mcp-body-too-large", h.post("/mcp", body: huge, type: "application/json", headers: [("Accept", "application/json, text/event-stream")]))
            #expect(r.status == 413)
            r = try await h.matches("guard-wrong-method-mcp", RawRequest(method: "PUT", path: "/mcp", headers: h.auth([("Accept", "application/json, text/event-stream")]), body: Data()))
            #expect(r.status == 400)
        }
    }

    @Test func originsFollowThePolicy() async throws {
        try await runMCP { h in
            let mcp = MCPClient(h)
            let body = MCPClient.initializeBody
            var r = try await h.matches("guard-mcp-bad-origin", mcp.request("POST", body, headers: [("Origin", "http://evil.example")]), mode: .firstEvent)
            #expect(r.status == 403)
            r = try await h.matches("guard-mcp-localhost-origin", mcp.request("POST", body, headers: [("Origin", "http://127.0.0.1:\(h.port)")]), mode: .firstEvent)
            #expect(r.status == 200)
        }
        try await runMCP(MCPSample.configuration(originPolicy: .refuseAny)) { h in
            let mcp = MCPClient(h)
            let body = MCPClient.initializeBody
            var r = await h.exchange(mcp.request("POST", body, headers: [("Origin", "http://127.0.0.1:\(h.port)")]))
            #expect(r.status == 403)
            #expect(r.text.contains("origin_not_allowed"))
            r = await h.exchange(mcp.request("POST", body, headers: [("Origin", "http://evil.example")]))
            #expect(r.status == 403)
            r = await h.exchange(mcp.request("POST", body), mode: .firstEvent)
            #expect(r.status == 200)
        }
    }

    @Test func theMCPSwitchIsLive() async throws {
        try await runMCP { h in
            h.server.state.update { $0.mcp = false }
            let probe = RawRequest(method: "POST", path: "/mcp", headers: h.auth([("Content-Type", "application/json")]), body: Data("{}".utf8))
            let r = try await h.matches("switch-mcp-off", probe)
            #expect(r.status == 404)
            #expect(await h.exchange(h.get("/v1/health")).status == 200)
            h.server.state.update { $0.mcp = true }
            var mcp = MCPClient(h)
            #expect(try await mcp.initialize().status == 200)
        }
    }

    @Test func withoutMCPThereIsNoRoute() async throws {
        try await runMCP(nil) { h in
            let r = await h.exchange(RawRequest(method: "POST", path: "/mcp", headers: h.auth([("Content-Type", "application/json")]), body: Data("{}".utf8)))
            #expect(r.status == 404)
            #expect(r.text.contains("no_endpoint"))
        }
    }
}

extension ServerDocsAndSwitchTests {
    @Test func sessionsAndRefusalsAreLogged() async throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("fermium-mcp-log-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: support) }
        let paths = AppPaths(identity: SampleAPI.identity, envPrefix: "SAMPLE", libraryRoot: support)
        AppLog.configure(identity: SampleAPI.identity, categories: ["api"], paths: paths)
        try await runMCP(MCPSample.configuration(idleTimeout: 1)) { h in
            var ended = MCPClient(h)
            try await ended.open()
            #expect(try await ended.send(nil, ended.request("DELETE", nil), mode: .toEnd).status == 200)
            var idle = MCPClient(h)
            try await idle.open()
            _ = await h.exchange(RawRequest(method: "GET", path: "/v1/health"))
            try await Task.sleep(for: .seconds(2.5))
            #expect(try await idle.rpc("ping").status == 404)
        }
        AppLog.flush()
        let log = try String(contentsOf: paths.logFile, encoding: .utf8)
        let uuid = "[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}"
        #expect(log.range(of: #"INFO\s+api\s+MCP session started: "# + uuid + "\n", options: .regularExpression) != nil)
        #expect(log.range(of: "MCP session ended: \(uuid)\n", options: .regularExpression) != nil)
        #expect(log.range(of: "MCP session expired: \(uuid)\n", options: .regularExpression) != nil)
        #expect(log.range(of: #"WARN\s+api\s+GET /v1/health 401 \d+ ms \(unauthorized\)"#, options: .regularExpression) != nil)
        #expect(log.range(of: #"WARN\s+api\s+POST /mcp 404 \d+ ms \(mcp\)"#, options: .regularExpression) != nil)
        #expect(log.range(of: "POST /mcp 200 ", options: .regularExpression) != nil)
    }
}
