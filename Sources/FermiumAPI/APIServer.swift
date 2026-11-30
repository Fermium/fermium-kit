#if os(macOS)
import FermiumCore
import Foundation
import HTTPTypes
import Hummingbird
import Logging
import os

public final class APIServerState: Sendable {
    public struct Snapshot: Sendable {
        public var token = ""
        public var http = true
        public var mcp = false
        public var port = 0
    }

    private let lock: OSAllocatedUnfairLock<Snapshot>

    public init(token: String = "", http: Bool = true, mcp: Bool = false, port: Int = 0) {
        lock = OSAllocatedUnfairLock(initialState: Snapshot(token: token, http: http, mcp: mcp, port: port))
    }

    public var snapshot: Snapshot { lock.withLock { $0 } }
    public func update(_ change: @Sendable (inout Snapshot) -> Void) { lock.withLock { change(&$0) } }
}

struct APIContext: RequestContext {
    var coreContext: CoreRequestContextStorage
    let remoteIP: String?

    init(source: ApplicationRequestContextSource) {
        coreContext = .init(source: source)
        remoteIP = source.channel.remoteAddress?.ipAddress
    }
}

struct PathTemplate: Sendable {
    let segments: [String]

    init(_ path: String) {
        segments = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    }

    func match(_ parts: [String]) -> [String: String]? {
        guard segments.count == parts.count else { return nil }
        var params: [String: String] = [:]
        for (pattern, value) in zip(segments, parts) {
            if pattern.hasPrefix("{"), pattern.hasSuffix("}") {
                params[String(pattern.dropFirst().dropLast())] = value
            } else if pattern != value {
                return nil
            }
        }
        return params
    }
}

struct APIResponder: HTTPResponder {
    let configuration: APIConfiguration
    let handler: any APIHandler
    let state: APIServerState
    let limiter: RateLimiter
    let guardrail: RequestGuard
    let templates: [(Endpoint, PathTemplate)]
    let prefixes: Set<String>
    let sessions: MCPSessions?

    init(configuration: APIConfiguration, handler: any APIHandler, state: APIServerState, sessions: MCPSessions? = nil) {
        self.configuration = configuration
        self.handler = handler
        self.state = state
        self.sessions = sessions
        limiter = RateLimiter(limits: configuration.limits)
        guardrail = RequestGuard(identity: configuration.identity)
        templates = configuration.description.endpoints.map { ($0, PathTemplate($0.path)) }
        prefixes = Set(templates.compactMap { $0.1.segments.first })
    }

    func respond(to request: Request, context: APIContext) async throws -> Hummingbird.Response {
        let started = ContinuousClock.now
        let path = request.uri.path
        let reply = await route(request, context, path: path)
        let ms = (ContinuousClock.now - started).components
        let elapsed = Double(ms.seconds) * 1000 + Double(ms.attoseconds) / 1e15
        let line = "\(request.method.rawValue) \(path) \(reply.status) \(String(format: "%.0f", elapsed)) ms\(reply.errorCode.map { " (\($0))" } ?? "")"
        if reply.status >= 500 {
            AppLog.error("api", line)
        } else if reply.status >= 400 {
            AppLog.warning("api", line)
        } else {
            AppLog.info("api", line)
        }
        return Self.response(reply)
    }

    private func route(_ request: Request, _ context: APIContext, path: String) async -> APIReply {
        let s = state.snapshot
        if let refused = guardrail.checkPeer(context.remoteIP) { return refused }
        if let refused = guardrail.checkHost(request.head.authority, port: s.port) { return refused }
        let method = request.method.rawValue

        if path == "/" || path == "/openapi.json" {
            guard s.http else { return .error(.notFound(wire("HTTP API is off"), code: "http_off")) }
            guard method == "GET" || method == "HEAD" else {
                return .error(code: "method_not_allowed", message: wire("Use GET"), status: 405)
            }
            if path == "/" {
                let page = configuration.description.docsHTML(port: s.port, theme: configuration.docs.theme, intro: configuration.docs.intro(s.port))
                return .text(page, type: "text/html; charset=utf-8")
            }
            return .text(String(decoding: configuration.description.openAPIJSON(port: s.port), as: UTF8.self), type: "application/json; charset=utf-8")
        }

        if path == "/mcp", let sessions, let mcp = configuration.mcp {
            guard s.mcp else { return .error(.notFound(wire("MCP server is off"), code: "mcp_off")) }
            if mcp.originPolicy == .refuseAny,
               let refused = guardrail.checkOrigin(request.headers[.origin], policy: .refuseAny, method: method, path: path) { return refused }
            if let refused = guardrail.checkBearer(request.headers[.authorization], token: s.token, method: method, path: path) { return refused }
            guard let apiRequest = await collect(request, path: path) else {
                let megabytes = configuration.limits.maxBodyBytes / 1_048_576
                return .error(code: "too_large", message: wire("Requests can be at most \(megabytes) MB"), status: 413)
            }
            return await sessions.handle(apiRequest)
        }

        let parts = path.split(separator: "/", omittingEmptySubsequences: true).map { $0.removingPercentEncoding ?? String($0) }
        let rawFirst = path.split(separator: "/", omittingEmptySubsequences: true).first.map(String.init)
        guard let rawFirst, prefixes.contains(rawFirst) else {
            return .error(.notFound(wire("No endpoint at \(path)"), code: "no_endpoint"))
        }
        guard s.http else { return .error(.notFound(wire("HTTP API is off"), code: "http_off")) }
        if let refused = guardrail.checkOrigin(request.headers[.origin], policy: .refuseAny, method: method, path: path) { return refused }

        let matches = templates.compactMap { endpoint, template in template.match(parts).map { (endpoint, $0) } }
        let chosen = matches.first { $0.0.verb.rawValue == method }
        if chosen?.0.authenticated ?? true,
           let refused = guardrail.checkBearer(request.headers[.authorization], token: s.token, method: method, path: path) {
            return refused
        }
        if let wait = limiter.admit(bucket: chosen?.0.rateBucket) {
            return .error(code: "rate_limited", message: wire("Too many requests. Try again in \(wait) seconds"), status: 429, headers: [("Retry-After", String(wait))])
        }
        guard let (endpoint, params) = chosen else {
            if !matches.isEmpty { return .error(code: "method_not_allowed", message: wire("\(method) isn't allowed on \(path)"), status: 405) }
            return .error(.notFound(wire("No endpoint at \(path)"), code: "no_endpoint"))
        }
        guard let apiRequest = await collect(request, path: path) else {
            let megabytes = configuration.limits.maxBodyBytes / 1_048_576
            return .error(code: "too_large", message: wire("Requests can be at most \(megabytes) MB"), status: 413)
        }
        return await handler.handle(apiRequest, route: endpoint, params: params)
    }

    private func collect(_ request: Request, path: String) async -> APIRequest? {
        let body: Data
        do {
            let buffer = try await request.body.collect(upTo: configuration.limits.maxBodyBytes)
            body = Data(buffer.readableBytesView)
        } catch {
            return nil
        }
        var headers: [String: String] = [:]
        for field in request.headers {
            let name = field.name.canonicalName
            headers[name] = headers[name].map { "\($0), \(field.value)" } ?? field.value
        }
        var query: [String: String] = [:]
        if let q = request.uri.query {
            for item in URLComponents(string: "?" + q)?.queryItems ?? [] { query[item.name] = item.value ?? "" }
        }
        return APIRequest(method: request.method.rawValue, path: path, query: query, headers: headers, body: body)
    }

    static func response(_ reply: APIReply) -> Hummingbird.Response {
        var fields = HTTPFields()
        for (name, value) in reply.headers {
            if let n = HTTPField.Name(name) { fields.append(HTTPField(name: n, value: value)) }
        }
        fields[.cacheControl] = fields[.cacheControl] ?? "no-store"
        fields[.init("X-Content-Type-Options")!] = "nosniff"
        let status = HTTPResponse.Status(code: reply.status)
        if let stream = reply.stream {
            return Hummingbird.Response(status: status, headers: fields, body: ResponseBody(asyncSequence: stream.map { ByteBuffer(bytes: $0) }))
        }
        return Hummingbird.Response(status: status, headers: fields, body: ResponseBody(byteBuffer: ByteBuffer(bytes: reply.body)))
    }
}

public enum APIServerError: Error, Sendable {
    case stoppedBeforeListening
}

public final class APIServer: Sendable {
    public let configuration: APIConfiguration
    public let state: APIServerState
    private let handler: any APIHandler
    private let sessions: MCPSessions?
    private let onExit: @Sendable (Error?) -> Void
    private let task = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)

    public init(configuration: APIConfiguration, handler: any APIHandler, onExit: @escaping @Sendable (Error?) -> Void = { _ in }) {
        self.configuration = configuration
        self.handler = handler
        self.onExit = onExit
        let state = APIServerState(token: configuration.tokenStore.load(), http: true, mcp: configuration.mcp != nil, port: configuration.port)
        self.state = state
        sessions = configuration.mcp.map { MCPSessions(configuration: $0, identity: configuration.identity, state: state) }
    }

    @discardableResult
    public func start() async throws -> Int {
        if task.withLock({ $0 != nil }) { return state.snapshot.port }
        let (events, continuation) = AsyncThrowingStream<Int, Error>.makeStream()
        var logger = Logger(label: configuration.identity.bundleID + ".api")
        logger.logLevel = .critical
        let state = state
        let port = configuration.port
        let app = Application(
            responder: APIResponder(configuration: configuration, handler: handler, state: state, sessions: sessions),
            server: .http1(configuration: .init(idleTimeout: .seconds(600))),
            configuration: .init(address: .hostname("127.0.0.1", port: port), serverName: nil),
            onServerRunning: { channel in
                let bound = channel.localAddress?.port ?? port
                state.update { $0.port = bound }
                continuation.yield(bound)
            },
            logger: logger
        )
        let onExit = onExit
        let running = Task {
            do {
                try await app.run()
                continuation.finish()
                onExit(nil)
            } catch {
                continuation.finish(throwing: error)
                onExit(error)
            }
        }
        task.withLock { $0 = running }
        do {
            for try await bound in events { return bound }
        } catch {
            task.withLock { $0 = nil }
            throw error
        }
        task.withLock { $0 = nil }
        throw APIServerError.stoppedBeforeListening
    }

    public func stop() async {
        guard let running = task.withLock({ current -> Task<Void, Never>? in
            defer { current = nil }
            return current
        }) else { return }
        await sessions?.closeAll()
        running.cancel()
        await running.value
    }

    @discardableResult
    public func rotateToken() -> String {
        let token = configuration.tokenStore.rotate()
        state.update { $0.token = token }
        return token
    }
}
#endif
