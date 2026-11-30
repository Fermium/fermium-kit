import Foundation

public enum Copy {
    public static func lines(_ text: String) -> String {
        var t = text
            .replacingOccurrences(of: " \u{2014} ", with: ", ")
            .replacingOccurrences(of: "\u{2014}", with: ", ")
            .replacingOccurrences(of: " \u{2013} ", with: ", ")
            .replacingOccurrences(of: "\u{2013}", with: "-")
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        let out = t.components(separatedBy: "\n").map { splitLine($0) }.filter { !$0.isEmpty }
        return out.joined(separator: "\n")
    }

    private static func splitLine(_ line: String) -> String {
        var out = ""
        var rest = Substring(line.trimmingCharacters(in: .whitespaces))
        while let r = rest.range(of: ". ") {
            let before = rest[..<r.lowerBound]
            let tail = rest[r.upperBound...].drop { $0 == " " }
            if let next = tail.first, next.isUppercase, !before.hasSuffix("Inc") {
                out += before + "\n"
                rest = tail
            } else {
                out += rest[..<r.upperBound]
                rest = rest[r.upperBound...]
            }
        }
        out += rest
        if out.hasSuffix("."), !out.hasSuffix("Inc."), !out.hasSuffix("...") { out.removeLast() }
        return out.split(separator: "\n", omittingEmptySubsequences: true)
            .map { piece -> String in
                var s = piece.trimmingCharacters(in: .whitespaces)
                if s.hasSuffix("."), !s.hasSuffix("Inc."), !s.hasSuffix("...") { s.removeLast() }
                return s
            }
            .joined(separator: "\n")
    }
}
