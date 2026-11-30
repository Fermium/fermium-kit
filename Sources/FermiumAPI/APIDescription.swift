#if os(macOS)
import FermiumCore
import Foundation

public struct APIDescription: Sendable {
    public var title: String
    public var docsTitle: String?
    public var version: String
    public var summary: String
    public var tokenPath: String
    public var bearerDescription: String
    public var license: License?
    public var serverNote: String?
    public var endpoints: [Endpoint]
    public var components: [(String, Schema)]
    public var responseComponents: [ResponseComponent]
    public var commonResponses: [Int]
    public var pathExamples: [String: String]
    public var jsonStyle: JSONStyle
    public var copyRule: (@Sendable (String) -> String)?

    public init(title: String, docsTitle: String? = nil, version: String, summary: String, tokenPath: String, bearerDescription: String,
                license: License? = nil, serverNote: String? = nil, endpoints: [Endpoint], components: [(String, Schema)],
                responseComponents: [ResponseComponent] = [], commonResponses: [Int] = [], pathExamples: [String: String] = [:],
                jsonStyle: JSONStyle = .ordered, copyRule: (@Sendable (String) -> String)? = nil) {
        self.title = title
        self.docsTitle = docsTitle
        self.version = version
        self.summary = summary
        self.tokenPath = tokenPath
        self.bearerDescription = bearerDescription
        self.license = license
        self.serverNote = serverNote
        self.endpoints = endpoints
        self.components = components
        self.responseComponents = responseComponents
        self.commonResponses = commonResponses
        self.pathExamples = pathExamples
        self.jsonStyle = jsonStyle
        self.copyRule = copyRule
    }

    public var tags: [String] {
        endpoints.map(\.tag).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    public func component(_ name: String) -> Schema? {
        components.first { $0.0 == name }?.1
    }

    public func baseURL(port: Int) -> String { "http://127.0.0.1:\(port)" }

    public var authHeader: String {
        "-H \"Authorization: Bearer $(cat \(tokenPath.replacingOccurrences(of: " ", with: "\\ ")))\""
    }

    public static let fermiumCopy: @Sendable (String) -> String = { Copy.lines($0) }

    func text(_ s: String) -> String { copyRule?(s) ?? s }

    public func openAPIJSON(port: Int) -> Data {
        Data((openAPIDocument(port: port).serialized(jsonStyle) + "\n").utf8)
    }

    public func openAPIDocument(port: Int) -> JSONValue {
        var paths: [(String, JSONValue)] = []
        for path in endpoints.map(\.path).reduce(into: [String](), { if !$0.contains($1) { $0.append($1) } }) {
            paths.append((path, .object(endpoints.filter { $0.path == path }.map { ($0.verb.rawValue.lowercased(), operation($0)) })))
        }
        var info: [(String, JSONValue)] = [("title", .string(title)), ("version", .string(version)), ("description", .string(text(summary)))]
        if let license { info.append(("license", .object([("name", .string(license.name)), ("identifier", .string(license.identifier))]))) }
        var server: [(String, JSONValue)] = [("url", .string(baseURL(port: port)))]
        if let serverNote { server.append(("description", .string(serverNote))) }
        var components: [(String, JSONValue)] = [
            ("securitySchemes", .object([("bearer", .object([
                ("type", "http"), ("scheme", "bearer"), ("description", .string(bearerDescription)),
            ]))])),
            ("schemas", .object(self.components.map { ($0.0, $0.1.json(text)) })),
        ]
        if !responseComponents.isEmpty {
            components.append(("responses", .object(responseComponents.map { c in
                ("E\(c.code)", .object([
                    ("description", .string(c.description)),
                    ("content", .object([("application/json", .object([("schema", .object([("$ref", .string("#/components/schemas/\(c.schema)"))]))]))])),
                ]))
            })))
        }
        return .object([
            ("openapi", "3.1.0"),
            ("info", .object(info)),
            ("servers", .array([.object(server)])),
            ("security", .array([.object([("bearer", .array([]))])])),
            ("tags", .array(tags.map { .object([("name", .string($0))]) })),
            ("paths", .object(paths)),
            ("components", .object(components)),
        ])
    }

    private func operation(_ e: Endpoint) -> JSONValue {
        var op: [(String, JSONValue)] = [
            ("operationId", .string(e.operationID)),
            ("tags", .array([.string(e.tag)])),
            ("summary", .string(e.summary)),
            ("description", .string(text(e.detail))),
        ]
        if let tool = e.mcpTool { op.append(("x-mcp-tool", .string(tool))) }
        if !e.authenticated { op.append(("security", .array([]))) }
        if !e.parameters.isEmpty {
            op.append(("parameters", .array(e.parameters.map { p in
                var pairs: [(String, JSONValue)] = [("name", .string(p.name)), ("in", .string(p.location.rawValue)), ("required", .bool(p.required))]
                if let d = p.description { pairs.append(("description", .string(d))) }
                pairs.append(("schema", p.schema.json(text)))
                if let example = p.example { pairs.append(("example", .string(example))) }
                return .object(pairs)
            })))
        }
        if !e.body.isEmpty {
            op.append(("requestBody", .object([("required", .bool(e.bodyRequired)), ("content", content(e.body))])))
        }
        var responses: [(String, JSONValue)] = e.responses.map { r in
            if let component = r.component { return (String(r.status), .object([("$ref", .string("#/components/responses/\(component)"))])) }
            var pairs: [(String, JSONValue)] = [("description", .string(r.description))]
            if !r.content.isEmpty { pairs.append(("content", content(r.content))) }
            return (String(r.status), .object(pairs))
        }
        for code in commonResponses where !e.responses.contains(where: { $0.status == code }) {
            responses.append((String(code), .object([("$ref", .string("#/components/responses/E\(code)"))])))
        }
        op.append(("responses", .object(responses)))
        return .object(op)
    }

    private func content(_ items: [Content]) -> JSONValue {
        .object(items.map { c in
            var pairs: [(String, JSONValue)] = [("schema", c.schema.json(text))]
            if let example = c.example { pairs.append(("example", example)) }
            return (c.mediaType, .object(pairs))
        })
    }

    public func curl(_ e: Endpoint, port: Int) -> [Snippet] {
        if !e.snippets.isEmpty { return e.snippets }
        var parts = ["curl -s"]
        if e.verb != .get { parts.append("-X \(e.verb.rawValue)") }
        if e.authenticated { parts.append(authHeader) }
        if let example = e.body.first(where: { $0.mediaType == "application/json" })?.example {
            parts.append("-H 'Content-Type: application/json' -d '\(example.inline())'")
        }
        parts.append(baseURL(port: port) + e.examplePath(fallback: pathExamples))
        return [Snippet(command: parts.joined(separator: " "))]
    }

    func responseExample(_ e: Endpoint) -> String? {
        e.responses.first { $0.status == 200 }?.content.first { $0.mediaType == "application/json" }?.example?.serialized()
    }
}
#endif
