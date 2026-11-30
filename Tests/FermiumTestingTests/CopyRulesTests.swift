import FermiumTesting
import Foundation
import Testing

@Suite struct CopyRulesTests {
    func write(_ text: String, name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @Test func flagsViolations() throws {
        let bad = try write("""
        let a = "Ends with a stop."
        let b = "Has a dash \\u{2014} no"
        let c = "Raw \u{2014} dash"
        let d = "One. Two"
        """, name: "SettingsView.swift")
        let rules = Set(CopyRules.check(sources: [bad], uiFiles: [bad]).map(\.rule))
        #expect(rules.contains(CopyRules.trailingFullStop))
        #expect(rules.contains(CopyRules.dash))
        #expect(rules.contains(CopyRules.oneSentence))
        let first = try #require(CopyRules.check(sources: [bad], uiFiles: []).first)
        #expect(first.line == 1)
        #expect(first.text == "Ends with a stop.")
    }

    @Test func acceptsCleanSource() throws {
        let clean = try write("""
        let a = "Plain line"
        let b = "Version 1.2.3"
        let c = "Loading..."
        // "ignored."
        """, name: "Clean.swift")
        #expect(CopyRules.check(sources: [clean], uiFiles: [clean]).isEmpty)
    }

    @Test func allowListSkipsStrings() throws {
        let file = try write("let a = \"Peel Good Inc.\"\n", name: "A.swift")
        #expect(CopyRules.check(sources: [file], uiFiles: [], allow: ["Peel Good Inc."]).isEmpty)
        #expect(CopyRules.check(sources: [file], uiFiles: []).count == 1)
    }
}
