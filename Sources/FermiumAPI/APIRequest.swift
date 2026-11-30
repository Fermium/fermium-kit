#if os(macOS)
import Foundation

func wire(_ message: String) -> String { message + "." }

public struct APIError: Error, Sendable {
    public var status: Int
    public var code: String
    public var message: String

    public init(status: Int, code: String, message: String) {
        self.status = status
        self.code = code
        self.message = message
    }

    public static func badRequest(_ message: String, code: String = "bad_request") -> APIError { APIError(status: 400, code: code, message: message) }
    public static func notFound(_ message: String, code: String = "not_found") -> APIError { APIError(status: 404, code: code, message: message) }
}

public struct APIRequest: Sendable {
    public var method: String
    public var path: String
    public var query: [String: String]
    public var headers: [String: String]
    public var body: Data

    public init(method: String, path: String, query: [String: String] = [:], headers: [String: String] = [:], body: Data = Data()) {
        self.method = method
        self.path = path
        self.query = query
        self.headers = Dictionary(headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { a, b in "\(a), \(b)" })
        self.body = body
    }

    public func header(_ name: String) -> String? { headers[name.lowercased()] }

    public func multipart() throws -> Multipart? {
        guard let boundary = Multipart.boundary(from: header("content-type") ?? "") else { return nil }
        return try Multipart(data: body, boundary: boundary)
    }
}

public protocol APIHandler: Sendable {
    func handle(_ request: APIRequest, route: Endpoint, params: [String: String]) async -> APIReply
}

public struct APIReply: Sendable {
    public var status: Int
    public var headers: [(String, String)]
    public var body: Data
    public var errorCode: String?
    public var stream: AsyncThrowingStream<Data, Error>?

    public init(status: Int, headers: [(String, String)] = [], body: Data = Data(), errorCode: String? = nil,
                stream: AsyncThrowingStream<Data, Error>? = nil) {
        self.status = status
        self.headers = headers
        self.body = body
        self.errorCode = errorCode
        self.stream = stream
    }

    public static func json(_ value: JSONValue, status: Int = 200) -> APIReply {
        APIReply(status: status, headers: [("Content-Type", "application/json; charset=utf-8")], body: Data((value.serialized(.foundation) + "\n").utf8))
    }

    public static func json<T: Encodable>(_ value: T, status: Int = 200) -> APIReply {
        let data = (try? APIJSON.encoder.encode(value)) ?? Data()
        return APIReply(status: status, headers: [("Content-Type", "application/json; charset=utf-8")], body: data + Data("\n".utf8))
    }

    public static func png(_ data: Data, headers: [(String, String)] = []) -> APIReply {
        APIReply(status: 200, headers: [("Content-Type", "image/png")] + headers, body: data)
    }

    public static func text(_ text: String, type: String, status: Int = 200) -> APIReply {
        APIReply(status: status, headers: [("Content-Type", type)], body: Data(text.utf8))
    }

    public static func error(code: String, message: String, status: Int, headers: [(String, String)] = []) -> APIReply {
        var reply = json(JSONValue.object([("error", .object([("code", .string(code)), ("message", .string(message))]))]), status: status)
        reply.headers += headers
        reply.errorCode = code
        return reply
    }

    public static func error(_ e: APIError, headers: [(String, String)] = []) -> APIReply {
        error(code: e.code, message: e.message, status: e.status, headers: headers)
    }
}

public enum APIJSON {
    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }()
}
#endif
