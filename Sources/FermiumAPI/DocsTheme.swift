#if os(macOS)
import Foundation

public struct DocsTheme: Sendable {
    public enum Layout: Sendable {
        case reference
        case compact
    }

    public struct Palette: Sendable {
        public var background: String?
        public var raised: String?
        public var foreground: String
        public var muted: String
        public var line: String
        public var code: String

        public init(background: String? = nil, raised: String? = nil, foreground: String, muted: String, line: String, code: String) {
            self.background = background
            self.raised = raised
            self.foreground = foreground
            self.muted = muted
            self.line = line
            self.code = code
        }
    }

    public struct VerbColours: Sendable {
        public var get: String
        public var post: String
        public var put: String
        public var delete: String
        public var patch: String?
        public var note: String?

        public init(get: String, post: String, put: String, delete: String, patch: String? = nil, note: String? = nil) {
            self.get = get
            self.post = post
            self.put = put
            self.delete = delete
            self.patch = patch
            self.note = note
        }

        static let system = VerbColours(get: "#28a745", post: "#0a84ff", put: "#ff9f0a", delete: "#ff3b30")
    }

    public var layout: Layout
    public var accent: String
    public var light: Palette
    public var dark: Palette
    public var verbs: VerbColours

    public init(layout: Layout, accent: String, light: Palette, dark: Palette, verbs: VerbColours) {
        self.layout = layout
        self.accent = accent
        self.light = light
        self.dark = dark
        self.verbs = verbs
    }

    public static let graphite = DocsTheme(
        layout: .reference,
        accent: "#5b5e66",
        light: Palette(background: "#f4f4f2", raised: "#ffffff", foreground: "#1d1e20", muted: "#6b6d72", line: "#dcdcd8", code: "#ececea"),
        dark: Palette(background: "#141517", raised: "#1b1c1f", foreground: "#e6e7e9", muted: "#8e9198", line: "#2a2c30", code: "#101113"),
        verbs: VerbColours(get: "#28a745", post: "#0a84ff", put: "#ff9f0a", delete: "#ff3b30", patch: "#bf5af2",
                           note: "Peel Good Inc.'s method colours; PATCH, which Peel Good doesn't have, takes system purple")
    )

    public static let paper = DocsTheme(
        layout: .compact,
        accent: "#0a84ff",
        light: Palette(foreground: "#1d1d1f", muted: "#6e6e73", line: "#d2d2d7", code: "#f5f5f7"),
        dark: Palette(foreground: "#f5f5f7", muted: "#a1a1a6", line: "#424245", code: "#1c1c1e"),
        verbs: .system
    )

    var verbCSS: String {
        var rules = [("get", verbs.get), ("post", verbs.post), ("put", verbs.put), ("delete", verbs.delete)]
        if let patch = verbs.patch { rules.append(("patch", patch)) }
        let line = rules.map { ".\($0.0) { background: \($0.1); }" }.joined(separator: " ")
        return verbs.note.map { "/* \($0) */\n" + line } ?? line
    }

    var css: String {
        switch layout {
        case .reference: referenceCSS
        case .compact: compactCSS
        }
    }

    private func tokens(_ p: Palette) -> String {
        "--bg: \(p.background ?? ""); --raised: \(p.raised ?? ""); --fg: \(p.foreground); --muted: \(p.muted); --line: \(p.line); --code: \(p.code);"
    }

    private var referenceCSS: String {
        [
            ":root { color-scheme: dark light; \(tokens(dark)) }",
            "@media (prefers-color-scheme: light) { :root { \(tokens(light)) } }",
            "* { box-sizing: border-box; }",
            "body { margin: 0; background: var(--bg); color: var(--fg); font: 15px/1.55 -apple-system, BlinkMacSystemFont, sans-serif; display: grid; grid-template-columns: 260px minmax(0, 1fr); }",
            "::selection { background: \(accent); color: #fff; }",
            "nav { position: sticky; top: 0; height: 100vh; overflow-y: auto; padding: 28px 20px; border-right: 1px solid var(--line); font-size: 13px; }",
            "nav ul { list-style: none; margin: 0; padding: 0; } nav li { margin: 2px 0; } nav > ul > li { margin-bottom: 16px; }",
            ".brand { font-weight: 600; margin: 0 0 24px; } .tag { color: var(--muted); display: block; margin-bottom: 4px; }",
            "nav a { color: var(--fg); text-decoration: none; display: block; padding: 2px 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }",
            "nav a:hover { color: var(--muted); }",
            ".verb { display: inline-block; font: 600 11px ui-monospace, Menlo, monospace; color: #fff; border-radius: 5px; padding: 2px 7px; text-align: center; }",
            "nav .verb { font-size: 10px; min-width: 48px; margin-right: 6px; padding: 1px 5px; }",
            verbCSS,
            "main { max-width: 860px; padding: 40px 48px 96px; }",
            "h1 { font-size: 32px; font-weight: 600; letter-spacing: -0.02em; margin: 0 0 8px; }",
            ".lede { color: var(--muted); margin-top: 0; }",
            "h2 { font-size: 20px; font-weight: 600; margin: 56px 0 16px; padding-top: 8px; }",
            "h3 { font-size: 16px; font-weight: 600; margin: 8px 0 4px; }",
            "h4 { font-size: 13px; font-weight: 600; color: var(--muted); margin: 20px 0 6px; }",
            "p { margin: 4px 0; }",
            #"code, pre { font: 13px/1.5 ui-monospace, "SF Mono", Menlo, monospace; }"#,
            "pre { background: var(--code); border: 1px solid var(--line); padding: 12px 14px; border-radius: 8px; overflow-x: auto; white-space: pre-wrap; word-break: break-all; margin: 12px 0 0; }",
            ".op, .schema { background: var(--raised); border: 1px solid var(--line); border-radius: 12px; padding: 20px 24px; margin: 16px 0; scroll-margin-top: 16px; }",
            ".line { display: flex; gap: 12px; align-items: baseline; }",
            ".op .verb { min-width: 52px; }",
            ".path { font-size: 14px; }",
            ".meta, .dim { color: var(--muted); }",
            "table { border-collapse: collapse; width: 100%; font-size: 14px; } td { border-top: 1px solid var(--line); padding: 6px 12px 6px 0; vertical-align: top; }",
            "td:first-child { white-space: nowrap; }",
            "a { color: var(--fg); text-decoration-color: var(--muted); text-underline-offset: 3px; }",
            "@media (max-width: 760px) { body { display: block; } nav { position: static; height: auto; border-right: 0; border-bottom: 1px solid var(--line); } main { padding: 24px 16px 64px; } }",
        ].joined(separator: "\n")
    }

    private func compactTokens(_ p: Palette) -> String {
        "--fg: \(p.foreground); --muted: \(p.muted); --line: \(p.line); --code: \(p.code);"
    }

    private var compactCSS: String {
        [
            ":root { color-scheme: light dark; \(compactTokens(light)) }",
            "@media (prefers-color-scheme: dark) { :root { \(compactTokens(dark)) } }",
            "body { font: 14px/1.5 -apple-system, BlinkMacSystemFont, sans-serif; color: var(--fg); max-width: 900px; margin: 0 auto; padding: 24px; }",
            "h1 { font-size: 28px; margin: 0 0 8px; } h2 { margin-top: 36px; border-bottom: 1px solid var(--line); padding-bottom: 4px; }",
            "h4 { margin: 14px 0 4px; font-size: 12px; text-transform: uppercase; color: var(--muted); letter-spacing: .04em; }",
            "code, pre { font: 12.5px ui-monospace, SFMono-Regular, Menlo, monospace; }",
            "pre { background: var(--code); padding: 10px 12px; border-radius: 8px; overflow-x: auto; white-space: pre-wrap; word-break: break-all; }",
            ".op { border: 1px solid var(--line); border-radius: 10px; padding: 12px 16px; margin: 14px 0; }",
            ".line { display: flex; gap: 10px; align-items: center; flex-wrap: wrap; }",
            ".verb { font: 600 11px ui-monospace, monospace; color: #fff; border-radius: 5px; padding: 2px 7px; }",
            verbCSS,
            ".path { font-size: 14px; font-weight: 600; } .summary { color: var(--muted); }",
            "table { border-collapse: collapse; width: 100%; } td { border-top: 1px solid var(--line); padding: 4px 8px 4px 0; vertical-align: top; }",
            ".opt { color: var(--muted); font-size: 11px; } details.schema { margin: 8px 0; } summary { cursor: pointer; font-weight: 600; }",
            "a { color: \(accent); text-decoration: none; }",
        ].joined(separator: "\n")
    }
}
#endif
