#if os(macOS)
import Foundation

public enum JSONStyle: Sendable {
    case ordered
    case foundation
}

public indirect enum JSONValue: Sendable, Equatable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([(String, JSONValue)])

    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSONValue)...) { self = .object(elements) }

    public static func == (a: JSONValue, b: JSONValue) -> Bool {
        a.serialized() == b.serialized()
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let pairs) = self { return pairs.first { $0.0 == key }?.1 }
        return nil
    }

    public var stringValue: String? {
        if case .string(let s) = self { s } else { nil }
    }

    public func serialized(_ style: JSONStyle = .ordered) -> String {
        var out = ""
        write(to: &out, style: style, level: 0)
        return out
    }

    public func inline() -> String {
        switch self {
        case .array(let items):
            return "[" + items.map { $0.inline() }.joined(separator: ", ") + "]"
        case .object(let pairs):
            return "{" + pairs.map { Self.quote($0.0) + ": " + $0.1.inline() }.joined(separator: ", ") + "}"
        default:
            return serialized()
        }
    }

    private func write(to out: inout String, style: JSONStyle, level: Int) {
        let pad = { (n: Int) in String(repeating: "  ", count: n) }
        switch self {
        case .string(let s): out += Self.quote(s)
        case .number(let n): out += Self.format(n)
        case .bool(let b): out += b ? "true" : "false"
        case .null: out += "null"
        case .array(let items):
            if items.isEmpty {
                out += style == .foundation ? "[\n\n" + pad(level) + "]" : "[]"
                return
            }
            out += "[\n"
            for (i, item) in items.enumerated() {
                out += pad(level + 1)
                item.write(to: &out, style: style, level: level + 1)
                out += (i < items.count - 1 ? ",\n" : "\n")
            }
            out += pad(level) + "]"
        case .object(let given):
            if given.isEmpty {
                out += style == .foundation ? "{\n\n" + pad(level) + "}" : "{}"
                return
            }
            let pairs = style == .foundation ? given.sorted { $0.0 < $1.0 } : given
            let colon = style == .foundation ? " : " : ": "
            out += "{\n"
            for (i, (key, value)) in pairs.enumerated() {
                out += pad(level + 1) + Self.quote(key) + colon
                value.write(to: &out, style: style, level: level + 1)
                out += (i < pairs.count - 1 ? ",\n" : "\n")
            }
            out += pad(level) + "}"
        }
    }

    static func format(_ n: Double) -> String {
        n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
    }

    static func quote(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case let c where c.value < 0x20: out += String(format: "\\u%04x", c.value)
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}

extension JSONValue {
    public init?(parsing text: String) {
        var parser = Parser(Array(text.unicodeScalars))
        guard let value = parser.value() else { return nil }
        parser.skip()
        guard parser.index == parser.scalars.count else { return nil }
        self = value
    }

    private struct Parser {
        let scalars: [Unicode.Scalar]
        var index = 0

        init(_ scalars: [Unicode.Scalar]) { self.scalars = scalars }

        mutating func skip() {
            while index < scalars.count, scalars[index].properties.isWhitespace { index += 1 }
        }

        mutating func eat(_ c: Unicode.Scalar) -> Bool {
            skip()
            guard index < scalars.count, scalars[index] == c else { return false }
            index += 1
            return true
        }

        mutating func word(_ w: String, _ v: JSONValue) -> JSONValue? {
            let s = Array(w.unicodeScalars)
            guard index + s.count <= scalars.count, Array(scalars[index..<index + s.count]) == s else { return nil }
            index += s.count
            return v
        }

        mutating func value() -> JSONValue? {
            skip()
            guard index < scalars.count else { return nil }
            switch scalars[index] {
            case "{": return object()
            case "[": return array()
            case "\"": return string().map { .string($0) }
            case "t": return word("true", .bool(true))
            case "f": return word("false", .bool(false))
            case "n": return word("null", .null)
            default: return number()
            }
        }

        mutating func object() -> JSONValue? {
            index += 1
            var pairs: [(String, JSONValue)] = []
            if eat("}") { return .object(pairs) }
            while true {
                skip()
                guard index < scalars.count, scalars[index] == "\"", let key = string(), eat(":"), let v = value() else { return nil }
                pairs.append((key, v))
                if eat(",") { continue }
                return eat("}") ? .object(pairs) : nil
            }
        }

        mutating func array() -> JSONValue? {
            index += 1
            var items: [JSONValue] = []
            if eat("]") { return .array(items) }
            while true {
                guard let v = value() else { return nil }
                items.append(v)
                if eat(",") { continue }
                return eat("]") ? .array(items) : nil
            }
        }

        mutating func number() -> JSONValue? {
            let start = index
            while index < scalars.count, "+-0123456789.eE".unicodeScalars.contains(scalars[index]) { index += 1 }
            var text = ""
            text.unicodeScalars.append(contentsOf: scalars[start..<index])
            return Double(text).map { .number($0) }
        }

        mutating func string() -> String? {
            index += 1
            var out = String.UnicodeScalarView()
            while index < scalars.count {
                let c = scalars[index]
                index += 1
                if c == "\"" { return String(out) }
                guard c == "\\" else { out.append(c); continue }
                guard index < scalars.count else { return nil }
                let e = scalars[index]
                index += 1
                switch e {
                case "n": out.append("\n")
                case "t": out.append("\t")
                case "r": out.append("\r")
                case "b": out.append("\u{08}")
                case "f": out.append("\u{0c}")
                case "u":
                    guard var code = hex4() else { return nil }
                    if (0xD800..<0xDC00).contains(code), index + 1 < scalars.count, scalars[index] == "\\", scalars[index + 1] == "u" {
                        index += 2
                        guard let low = hex4() else { return nil }
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                    }
                    guard let scalar = Unicode.Scalar(code) else { return nil }
                    out.append(scalar)
                default: out.append(e)
                }
            }
            return nil
        }

        mutating func hex4() -> UInt32? {
            guard index + 4 <= scalars.count else { return nil }
            var text = ""
            text.unicodeScalars.append(contentsOf: scalars[index..<index + 4])
            index += 4
            return UInt32(text, radix: 16)
        }
    }
}
#endif
