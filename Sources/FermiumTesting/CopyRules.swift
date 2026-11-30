import Foundation

public struct Violation: Sendable, Hashable, CustomStringConvertible {
    public let file: URL
    public let line: Int
    public let text: String
    public let rule: String

    public init(file: URL, line: Int, text: String, rule: String) {
        self.file = file
        self.line = line
        self.text = text
        self.rule = rule
    }

    public var description: String { "\(file.path):\(line): \(rule): \"\(text)\"" }
}

public enum CopyRules {
    public static let trailingFullStop = "no full stop at the end of a string"
    public static let dash = "no em or en dashes"
    public static let oneSentence = "one sentence per line"

    public static func check(sources: [URL], uiFiles: [URL], allow: [String] = []) -> [Violation] {
        var found: [Violation] = []
        let ui = Set(uiFiles.map { $0.standardizedFileURL.path })
        var seen = Set<String>()
        for file in sources + uiFiles {
            let path = file.standardizedFileURL.path
            guard seen.insert(path).inserted, let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let isUI = ui.contains(path)
            for (index, line) in text.components(separatedBy: "\n").enumerated() {
                for lit in literals(line) where !allow.contains(lit) {
                    let n = index + 1
                    if lit.contains("\u{2014}") || lit.contains("\u{2013}") {
                        found.append(Violation(file: file, line: n, text: lit, rule: dash))
                    }
                    if endsWithFullStop(lit) {
                        found.append(Violation(file: file, line: n, text: lit, rule: trailingFullStop))
                    }
                    if isUI, lit.contains(". ") {
                        found.append(Violation(file: file, line: n, text: lit, rule: oneSentence))
                    }
                }
            }
        }
        return found
    }

    public static func literals(_ line: String) -> [String] {
        let code = line.trimmingCharacters(in: .whitespaces)
        if code.hasPrefix("//") || line.contains("hasPrefix(") || line.contains("hasSuffix(") { return [] }
        return line.matches(of: /"((?:[^"\\]|\\.)*)"/).map { String($0.output.1) }
    }

    private static func endsWithFullStop(_ literal: String) -> Bool {
        guard literal.count > 1 else { return false }
        let trimmed = literal.hasSuffix("\\n") ? String(literal.dropLast(2)) : literal
        guard trimmed.hasSuffix("."), !trimmed.hasSuffix("..") else { return false }
        guard let last = trimmed.last(where: { $0 != "." }) else { return false }
        return last.isLetter || last.isNumber || ")\u{201D}\u{2019}".contains(last)
    }
}
