#if os(macOS)
import Foundation

public indirect enum Schema: Sendable {
    case string(String? = nil, values: [String]? = nil, format: String? = nil, nullable: Bool = false, mediaType: String? = nil)
    case integer(String? = nil, min: Int? = nil, max: Int? = nil, nullable: Bool = false)
    case number(String? = nil, min: Double? = nil, max: Double? = nil, nullable: Bool = false)
    case boolean(String? = nil)
    case array(Schema, String? = nil)
    case object([Field], String? = nil)
    case ref(String, String? = nil)
    case secondsOrTime(String? = nil)
    case secondsOrWord(String? = nil, word: String)

    public var summary: String? {
        switch self {
        case .string(let d, _, _, _, _), .integer(let d, _, _, _), .number(let d, _, _, _), .boolean(let d), .array(_, let d),
             .object(_, let d), .ref(_, let d), .secondsOrTime(let d), .secondsOrWord(let d, _): d
        }
    }

    public var typeName: String {
        switch self {
        case .string(_, let values, let format, let nullable, _):
            if format == "binary" { return "file" }
            return (values?.joined(separator: " | ") ?? format.map { "string (\($0))" } ?? "string") + (nullable ? " or null" : "")
        case .integer(_, _, _, let nullable): return "integer" + (nullable ? " or null" : "")
        case .number(_, _, _, let nullable): return "number" + (nullable ? " or null" : "")
        case .boolean: return "boolean"
        case .array(let item, _): return "array of \(item.typeName)"
        case .object: return "object"
        case .ref(let name, _): return name
        case .secondsOrTime: return "number or string"
        case .secondsOrWord(_, let word): return "number, \(word) or null"
        }
    }

    func fields(in description: APIDescription) -> [Field] {
        switch self {
        case .object(let fields, _): fields
        case .ref(let name, _): description.component(name)?.fields(in: description) ?? []
        case .array(let item, _): item.fields(in: description)
        default: []
        }
    }

    func json(_ text: (String) -> String) -> JSONValue {
        var pairs: [(String, JSONValue)] = []
        func type(_ t: String, _ nullable: Bool) -> JSONValue { nullable ? .array([.string(t), .string("null")]) : .string(t) }
        func describe() { if let d = summary { pairs.append(("description", .string(text(d)))) } }
        switch self {
        case .string(_, let values, let format, let nullable, let mediaType):
            pairs.append(("type", type("string", nullable)))
            if let format { pairs.append(("format", .string(format))) }
            if let values { pairs.append(("enum", .array(values.map { .string($0) } + (nullable ? [.null] : [])))) }
            if let mediaType { pairs.append(("contentMediaType", .string(mediaType))) }
            describe()
        case .integer(_, let min, let max, let nullable):
            pairs.append(("type", type("integer", nullable)))
            if let min { pairs.append(("minimum", .number(Double(min)))) }
            if let max { pairs.append(("maximum", .number(Double(max)))) }
            describe()
        case .number(_, let min, let max, let nullable):
            pairs.append(("type", type("number", nullable)))
            if let min { pairs.append(("minimum", .number(min))) }
            if let max { pairs.append(("maximum", .number(max))) }
            describe()
        case .boolean:
            pairs.append(("type", "boolean"))
            describe()
        case .array(let item, _):
            pairs.append(("type", "array"))
            pairs.append(("items", item.json(text)))
            describe()
        case .object(let fields, _):
            pairs.append(("type", "object"))
            describe()
            pairs.append(("properties", .object(fields.map { ($0.name, $0.schema.json(text)) })))
            let required = fields.filter(\.required).map { JSONValue.string($0.name) }
            if !required.isEmpty { pairs.append(("required", .array(required))) }
        case .ref(let name, let d):
            let ref = JSONValue.string("#/components/schemas/\(name)")
            guard let d else { return .object([("$ref", ref)]) }
            return .object([("allOf", .array([.object([("$ref", ref)])])), ("description", .string(text(d)))])
        case .secondsOrTime:
            pairs.append(("oneOf", .array([
                .object([("type", "number"), ("exclusiveMinimum", 0)]),
                .object([("type", "string"), ("format", "date-time")]),
                .object([("type", "string"), ("pattern", "^[0-9.]+$")]),
            ])))
            describe()
        case .secondsOrWord(_, let word):
            pairs.append(("oneOf", .array([
                .object([("type", "number")]),
                .object([("type", "string"), ("enum", .array([.string(word)]))]),
                .object([("type", "null")]),
            ])))
            describe()
        }
        return .object(pairs)
    }
}

public struct Field: Sendable {
    public var name: String
    public var schema: Schema
    public var required: Bool

    public init(_ name: String, _ schema: Schema, required: Bool = false) {
        self.name = name
        self.schema = schema
        self.required = required
    }
}

public enum Verb: String, Sendable, CaseIterable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

public struct Parameter: Sendable {
    public enum Location: String, Sendable {
        case path
        case query
    }

    public var name: String
    public var location: Location
    public var required: Bool
    public var schema: Schema
    public var example: String?
    public var description: String?

    public init(name: String, location: Location, required: Bool = false, schema: Schema, example: String? = nil, description: String? = nil) {
        self.name = name
        self.location = location
        self.required = required
        self.schema = schema
        self.example = example
        self.description = description
    }
}

public struct Content: Sendable {
    public var mediaType: String
    public var schema: Schema
    public var example: JSONValue?

    public init(mediaType: String, schema: Schema, example: JSONValue? = nil) {
        self.mediaType = mediaType
        self.schema = schema
        self.example = example
    }
}

public struct Response: Sendable {
    public var status: Int
    public var description: String
    public var content: [Content]
    public var component: String?

    public init(status: Int, description: String, content: [Content] = []) {
        self.status = status
        self.description = description
        self.content = content
        self.component = nil
    }

    public static func shared(_ status: Int) -> Response {
        var r = Response(status: status, description: "")
        r.component = "E\(status)"
        return r
    }
}

public struct Snippet: Sendable {
    public var title: String
    public var command: String

    public init(title: String = "", command: String) {
        self.title = title
        self.command = command
    }
}

public struct Endpoint: Sendable {
    public var verb: Verb
    public var path: String
    public var operationID: String
    public var tag: String
    public var summary: String
    public var detail: String
    public var parameters: [Parameter]
    public var body: [Content]
    public var bodyRequired: Bool
    public var responses: [Response]
    public var authenticated: Bool
    public var rateBucket: String?
    public var mcpTool: String?
    public var snippets: [Snippet]

    public init(verb: Verb, path: String, operationID: String, tag: String, summary: String, detail: String,
                parameters: [Parameter] = [], body: [Content] = [], bodyRequired: Bool = false, responses: [Response],
                authenticated: Bool = true, rateBucket: String? = nil, mcpTool: String? = nil, snippets: [Snippet] = []) {
        self.verb = verb
        self.path = path
        self.operationID = operationID
        self.tag = tag
        self.summary = summary
        self.detail = detail
        self.parameters = parameters
        self.body = body
        self.bodyRequired = bodyRequired
        self.responses = responses
        self.authenticated = authenticated
        self.rateBucket = rateBucket
        self.mcpTool = mcpTool
        self.snippets = snippets
    }

    public var examplePath: String { examplePath(fallback: [:]) }

    public func examplePath(fallback: [String: String]) -> String {
        parameters.filter { $0.location == .path }.reduce(path) { p, param in
            guard let example = param.example ?? fallback[param.name] else { return p }
            return p.replacingOccurrences(of: "{\(param.name)}", with: example.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? example)
        }
    }
}

public struct ResponseComponent: Sendable {
    public var code: Int
    public var description: String
    public var schema: String

    public init(code: Int, description: String, schema: String = "Error") {
        self.code = code
        self.description = description
        self.schema = schema
    }
}

public struct License: Sendable {
    public var name: String
    public var identifier: String

    public init(name: String, identifier: String) {
        self.name = name
        self.identifier = identifier
    }
}
#endif
