import CryptoKit
import FermiumAPI
import FermiumCore
import Foundation
import os
import Testing

enum SampleAPI {
    static let identity = AppIdentity(bundleID: "app.fermium.sample", name: "Peel Good Inc.", folderName: "Peel Good", version: "1.0", build: "1")
    static let pdf = Data("%PDF-1.4\n".utf8)
    static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    static let description = APIDescription(
        title: "Sample API",
        version: "1.0",
        summary: "A sample API for the server tests",
        tokenPath: "~/Library/Application Support/Peel Good/token",
        bearerDescription: "The token in the app's support folder",
        endpoints: [
            Endpoint(verb: .get, path: "/v1/health", operationID: "health", tag: "System", summary: "Health", detail: "Reports that the server is up",
                     responses: [Response(status: 200, description: "Health", content: [Content(mediaType: "application/json", schema: .ref("Health"))]), .shared(401)]),
            Endpoint(verb: .post, path: "/v1/print", operationID: "print", tag: "Labels", summary: "Print", detail: "Counts the bytes or form parts sent",
                     body: [Content(mediaType: "application/pdf", schema: .string(format: "binary"))], bodyRequired: true,
                     responses: [Response(status: 200, description: "Counted", content: [Content(mediaType: "application/json", schema: .ref("Health"))]), .shared(429)],
                     rateBucket: "print"),
            Endpoint(verb: .get, path: "/v1/previews/{name}", operationID: "preview", tag: "Labels", summary: "Preview", detail: "A PNG named by the path",
                     parameters: [Parameter(name: "name", location: .path, required: true, schema: .string(), example: "first")],
                     responses: [Response(status: 200, description: "PNG image", content: [Content(mediaType: "image/png", schema: .string(mediaType: "image/png"))])]),
            Endpoint(verb: .get, path: "/v1/open", operationID: "open", tag: "System", summary: "Open", detail: "Needs no token",
                     responses: [Response(status: 200, description: "Open", content: [Content(mediaType: "application/json", schema: .ref("Health"))])],
                     authenticated: false),
        ],
        components: [
            ("Health", .object([Field("status", .string(), required: true)])),
            ("Error", .object([Field("error", .object([Field("code", .string(), required: true), Field("message", .string(), required: true)]), required: true)])),
        ],
        responseComponents: [ResponseComponent(code: 401, description: "Token missing or wrong"), ResponseComponent(code: 429, description: "Too many requests")]
    )

    static func intro(port: Int) -> String { "<p>Sample on port \(port)</p>" }
    static let docs = APIDocs(theme: .paper, intro: intro)

    struct Handler: APIHandler {
        func handle(_ request: APIRequest, route: Endpoint, params: [String: String]) async -> APIReply {
            switch route.operationID {
            case "health", "open":
                return .json(["status": "ok"])
            case "print":
                do {
                    if let form = try request.multipart() {
                        return .json(["parts": .number(Double(form.parts.count)), "field": .string(form.field("note") ?? "")])
                    }
                } catch let e as APIError {
                    return .error(e)
                } catch {
                    return .error(code: "internal", message: "Failed.", status: 500)
                }
                return .json(["bytes": .number(Double(request.body.count))])
            case "preview":
                return .png(Data(pngSignature), headers: [("X-Name", params["name"] ?? "")])
            default:
                return .error(code: "no_endpoint", message: "No endpoint at \(request.path).", status: 404)
            }
        }
    }
}

final class Harness: Sendable {
    private let boundPort = OSAllocatedUnfairLock(initialState: 0)
    let server: APIServer
    let tokenURL: URL
    let directory: URL

    var port: Int { boundPort.withLock { $0 } }
    var token: String { server.state.snapshot.token }

    init(description: APIDescription = SampleAPI.description, handler: any APIHandler = SampleAPI.Handler(), limits: APILimits? = nil,
         docs: APIDocs = SampleAPI.docs, mcp: MCPConfiguration? = nil) throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("fermium-api-\(UUID().uuidString)", isDirectory: true)
        tokenURL = directory.appendingPathComponent("token")
        let configuration = APIConfiguration(
            port: 0,
            identity: SampleAPI.identity,
            tokenStore: TokenStore(url: tokenURL),
            limits: limits ?? APILimits(maxBodyBytes: 64 * 1024 * 1024, requestsPerMinute: 120, buckets: ["print": 30]),
            description: description,
            docs: docs,
            mcp: mcp
        )
        server = APIServer(configuration: configuration, handler: handler)
    }

    func start() async throws {
        let bound = try await server.start()
        boundPort.withLock { $0 = bound }
    }

    func stop() async {
        await server.stop()
        try? FileManager.default.removeItem(at: directory)
    }

    func auth(_ extra: [(String, String)] = []) -> [(String, String)] {
        [("Authorization", "Bearer \(token)")] + extra
    }

    func get(_ path: String, authorised: Bool = true, headers: [(String, String)] = []) -> RawRequest {
        RawRequest(method: "GET", path: path, headers: (authorised ? auth() : []) + headers)
    }

    func post(_ path: String, body: Data, type: String, headers: [(String, String)] = []) -> RawRequest {
        RawRequest(method: "POST", path: path, headers: auth([("Content-Type", type)] + headers), body: body)
    }

    func send(_ request: RawRequest, mode: ReadMode = .toEnd) async -> RawResponse? {
        await RawHTTP.send(port: port, request, mode: mode)
    }

    func exchange(_ request: RawRequest, mode: ReadMode = .toEnd) async -> RawResponse {
        await send(request, mode: mode) ?? RawResponse(status: 0, headers: [], body: Data())
    }

    func matches(_ name: String, _ request: RawRequest, mode: ReadMode = .toEnd) async throws -> RawResponse {
        let response = await exchange(request, mode: mode)
        let rendered = Golden.render(request, response, port: port, token: token)
        let diff = firstDifference(rendered, try fixture(name + ".golden"))
        #expect(diff == nil, "\(name): \(diff ?? "")")
        return response
    }
}

enum Golden {
    static let recorded = ["Content-Type", "Cache-Control", "X-Content-Type-Options", "Retry-After", "Allow", "WWW-Authenticate", "Mcp-Session-Id"]
    static let unrecorded: Set<String> = ["date", "connection", "keep-alive", "content-length", "transfer-encoding"]

    static func render(_ request: RawRequest, _ response: RawResponse, port: Int, token: String) -> String {
        var lines = ["request: \(request.method) \(request.path)", "request-host: \(request.host ?? "127.0.0.1:\(port)")"]
        for (name, value) in request.headers { lines.append("request-header: \(name): \(value)") }
        if let body = request.body {
            if body.count <= 4000, let text = String(data: body, encoding: .utf8) {
                lines.append("request-body: \(text.replacingOccurrences(of: "\r\n", with: "\\r\\n"))")
            } else {
                lines.append("request-body: \(body.count) bytes")
            }
        }
        lines.append("status: \(response.status)")
        for name in recorded {
            guard let value = response.header(name) else { lines.append("\(name): (absent)"); continue }
            if name == "Mcp-Session-Id" {
                lines.append("\(name): (present)")
            } else if name == "Retry-After", Int(value) != nil {
                lines.append("\(name): <seconds>")
            } else {
                lines.append("\(name): \(value)")
            }
        }
        let names = Set(response.headers.map { $0.0.lowercased() }).subtracting(unrecorded).sorted()
        lines.append("header-names: " + names.joined(separator: ", "))
        lines.append("body:")
        lines.append(body(request, response, port: port, token: token))
        return normalise(lines.joined(separator: "\n"), port: port, token: token) + "\n"
    }

    static func body(_ request: RawRequest, _ response: RawResponse, port: Int, token: String) -> String {
        if response.body.isEmpty { return "(empty)" }
        let raw = String(decoding: response.body, as: UTF8.self)
        let hash = request.path.hasPrefix("/mcp") ? "" : "\nbody-sha256: " + SHA256.hash(data: Data(normalise(raw, port: port, token: token).utf8)).map { String(format: "%02x", $0) }.joined()
        let type = response.header("Content-Type")?.lowercased() ?? ""
        if type.hasPrefix("text/event-stream") { return canonicalEvents(raw) }
        if type.hasPrefix("application/json"), let object = try? JSONSerialization.jsonObject(with: response.body, options: [.fragmentsAllowed]),
           let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes, .fragmentsAllowed]) {
            return String(decoding: data, as: UTF8.self) + "\n(\(raw.hasSuffix("\n") ? "trailing newline" : "no trailing newline"))" + hash
        }
        return raw + (raw.hasSuffix("\n") ? "" : "\n(no trailing newline)") + hash
    }

    static func canonicalEvents(_ raw: String) -> String {
        raw.components(separatedBy: "\n").map { line in
            guard line.hasPrefix("data:") else { return line }
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            guard let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8), options: [.fragmentsAllowed]),
                  let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]) else { return line }
            return "data: " + String(decoding: data, as: UTF8.self)
        }.joined(separator: "\n")
    }

    static func normalise(_ text: String, port: Int, token: String) -> String {
        var out = token.isEmpty ? text : text.replacingOccurrences(of: token, with: "<token>")
        out = replace("(?<![0-9])\(port)(?![0-9])", in: out, with: "<port>")
        out = replace("(?<![0-9.])\(NSRegularExpression.escapedPattern(for: SampleAPI.identity.version))(?![0-9]|\\.[0-9])", in: out, with: "<version>")
        out = replace("[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}", in: out, with: "<uuid>")
        return replace("Try again in \\d+ seconds", in: out, with: "Try again in <n> seconds")
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        let regex = try! NSRegularExpression(pattern: pattern)
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
