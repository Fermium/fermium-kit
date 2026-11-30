#if os(macOS)
import Foundation

public struct Multipart: Sendable {
    public struct Part: Sendable {
        public var name: String
        public var filename: String?
        public var contentType: String?
        public var data: Data

        public init(name: String, filename: String? = nil, contentType: String? = nil, data: Data) {
            self.name = name
            self.filename = filename
            self.contentType = contentType
            self.data = data
        }

        public var text: String { String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    public var parts: [Part]

    public static func boundary(from contentType: String) -> String? {
        guard contentType.lowercased().hasPrefix("multipart/form-data") else { return nil }
        for param in contentType.split(separator: ";").dropFirst() {
            let kv = param.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if kv.count == 2, kv[0].lowercased() == "boundary" {
                return kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }

    public init(parts: [Part]) { self.parts = parts }

    public init(data: Data, boundary: String) throws {
        let delimiter = Data("--\(boundary)".utf8)
        let headerEnd = Data("\r\n\r\n".utf8)
        var parts: [Part] = []
        guard var cursor = data.range(of: delimiter)?.upperBound else { throw APIError.badRequest(wire("Malformed multipart body"), code: "bad_multipart") }
        while true {
            let rest = data[cursor...]
            if rest.starts(with: Data("--".utf8)) { break }
            guard rest.starts(with: Data("\r\n".utf8)) else { throw APIError.badRequest(wire("Malformed multipart body"), code: "bad_multipart") }
            let start = cursor + 2
            guard let headerRange = data.range(of: headerEnd, in: start..<data.endIndex),
                  let next = data.range(of: Data("\r\n".utf8) + delimiter, in: headerRange.upperBound..<data.endIndex) else {
                throw APIError.badRequest(wire("Malformed multipart body"), code: "bad_multipart")
            }
            let headers = String(decoding: data[start..<headerRange.lowerBound], as: UTF8.self)
            var part = Part(name: "", filename: nil, contentType: nil, data: Data(data[headerRange.upperBound..<next.lowerBound]))
            for line in headers.components(separatedBy: "\r\n") {
                let kv = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                guard kv.count == 2 else { continue }
                switch kv[0].lowercased() {
                case "content-disposition":
                    part.name = Self.param("name", in: kv[1]) ?? ""
                    part.filename = Self.param("filename", in: kv[1])
                case "content-type":
                    part.contentType = kv[1]
                default: break
                }
            }
            parts.append(part)
            cursor = next.upperBound
        }
        self.parts = parts
    }

    private static func param(_ key: String, in header: String) -> String? {
        for item in header.split(separator: ";").dropFirst() {
            let kv = item.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if kv.count == 2, kv[0].lowercased() == key {
                return kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }

    public func field(_ name: String) -> String? {
        parts.first { $0.name == name && $0.filename == nil }?.text
    }

    public var files: [Part] { parts.filter { $0.filename != nil || $0.name == "file" || $0.name == "file[]" } }
}
#endif
