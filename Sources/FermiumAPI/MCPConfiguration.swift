#if os(macOS)
import Foundation

public struct MCPToolResult: Sendable {
    public enum Part: Sendable {
        case text(String)
        case png(Data)
    }

    public var parts: [Part]
    public var isError: Bool

    public init(_ parts: [Part], isError: Bool = false) {
        self.parts = parts
        self.isError = isError
    }

    public static func text(_ text: String) -> MCPToolResult {
        MCPToolResult([.text(text)])
    }

    public static func image(_ png: Data, caption: String? = nil) -> MCPToolResult {
        MCPToolResult((caption.map { [Part.text($0)] } ?? []) + [.png(png)])
    }

    public static func error(_ message: String) -> MCPToolResult {
        MCPToolResult([.text(message)], isError: true)
    }
}

public struct MCPToolAnnotations: Sendable {
    public var readOnly: Bool?
    public var destructive: Bool?
    public var idempotent: Bool?
    public var openWorld: Bool?

    public init(readOnly: Bool? = nil, destructive: Bool? = nil, idempotent: Bool? = nil, openWorld: Bool? = nil) {
        self.readOnly = readOnly
        self.destructive = destructive
        self.idempotent = idempotent
        self.openWorld = openWorld
    }
}

public struct MCPTool: Sendable {
    public var name: String
    public var title: String
    public var description: String
    public var inputSchema: Schema
    public var annotations: MCPToolAnnotations?
    public var call: @Sendable (JSONValue) async throws -> MCPToolResult

    public init(name: String, title: String, description: String, inputSchema: Schema = .object([]),
                annotations: MCPToolAnnotations? = nil, call: @escaping @Sendable (JSONValue) async throws -> MCPToolResult) {
        self.name = name
        self.title = title
        self.description = description
        self.inputSchema = inputSchema
        self.annotations = annotations
        self.call = call
    }

    public static func from(_ endpoint: Endpoint, in description: APIDescription? = nil,
                            handler: @escaping @Sendable (JSONValue) async throws -> MCPToolResult) -> MCPTool {
        var fields = endpoint.parameters.map { Field($0.name, $0.schema, required: $0.required) }
        if let body = endpoint.body.first?.schema {
            if let description {
                fields += body.fields(in: description)
            } else if case .object(let bodyFields, _) = body {
                fields += bodyFields
            }
        }
        return MCPTool(name: endpoint.mcpTool ?? endpoint.operationID, title: endpoint.summary, description: endpoint.detail,
                       inputSchema: .object(fields), annotations: MCPToolAnnotations(readOnly: endpoint.verb == .get), call: handler)
    }
}

public struct MCPConfiguration: Sendable {
    public var name: String
    public var instructions: String
    public var tools: [MCPTool]
    public var originPolicy: RequestGuard.OriginPolicy
    public var idleTimeout: TimeInterval

    public init(name: String, instructions: String, tools: [MCPTool], originPolicy: RequestGuard.OriginPolicy = .allowLoopback,
                idleTimeout: TimeInterval = 3600) {
        self.name = name
        self.instructions = instructions
        self.tools = tools
        self.originPolicy = originPolicy
        self.idleTimeout = idleTimeout
    }
}
#endif
