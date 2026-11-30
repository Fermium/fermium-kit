#if os(macOS)
import Foundation

extension APIDescription {
    public func docsHTML(port: Int, theme: DocsTheme, intro: String) -> String {
        let renderer = DocsRenderer(description: self, theme: theme, port: port)
        let head = [
            "<!doctype html>",
            "<html lang=\"en\">",
            "<head>",
            "<meta charset=\"utf-8\">",
            "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
            "<title>\(DocsRenderer.esc(docsTitle ?? title))</title>",
            "<style>\(theme.css)</style>",
            "</head>",
        ]
        let header = ["<header>", "<h1>\(DocsRenderer.esc(docsTitle ?? title))</h1>", intro, "</header>"]
        let body: [String]
        switch theme.layout {
        case .reference:
            body = ["<body>", renderer.nav, "<main>"] + header + [renderer.sections, "<h2 id=\"schemas\">Schemas</h2>", renderer.schemas, "</main>", "</body>", "</html>"]
        case .compact:
            body = ["<body>"] + header + ["<main>", renderer.sections, "<h2>Schemas</h2>", renderer.schemas, "</main>", "</body>", "</html>"]
        }
        return (head + body).joined(separator: "\n")
    }
}

struct DocsRenderer {
    let description: APIDescription
    let theme: DocsTheme
    let port: Int

    var reference: Bool { theme.layout == .reference }

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    func esc(_ s: String) -> String { Self.esc(s) }

    func verbClass(_ e: Endpoint) -> String { "verb \(e.verb.rawValue.lowercased())" }

    var nav: String {
        let index = description.tags.map { tag in
            let links = description.endpoints.filter { $0.tag == tag }.map {
                "<li><a href=\"#\(esc($0.operationID))\"><span class=\"\(verbClass($0))\">\($0.verb.rawValue)</span> \(esc($0.path))</a></li>"
            }.joined()
            return "<li><span class=\"tag\">\(esc(tag))</span><ul>\(links)</ul></li>"
        }.joined()
        let title = esc(description.docsTitle ?? description.title)
        return "<nav><p class=\"brand\">\(title)</p><ul>\(index)<li><span class=\"tag\">Reference</span><ul><li><a href=\"#schemas\">Schemas</a></li><li><a href=\"/openapi.json\">openapi.json</a></li></ul></li></ul></nav>"
    }

    var sections: String {
        description.tags.map { tag in
            let heading = reference ? "<h2 id=\"tag-\(esc(tag))\">\(esc(tag))</h2>" : "<h2>\(esc(tag))</h2>"
            return heading + "\n" + description.endpoints.filter { $0.tag == tag }.map { endpoint($0) }.joined(separator: "\n")
        }.joined(separator: "\n")
    }

    var schemas: String {
        if reference {
            return description.components.filter { !$0.1.fields(in: description).isEmpty }.map { name, schema in
                let summary = schema.summary.map { "<p>\(esc(description.text($0)))</p>" } ?? ""
                return "<section class=\"schema\" id=\"schema-\(esc(name))\"><h3>\(esc(name))</h3>\(summary)\(fields(schema))</section>"
            }.joined(separator: "\n")
        }
        return description.components.map { name, schema in
            "<details class=\"schema\" id=\"schema-\(esc(name))\"><summary>\(esc(name))</summary>\(fields(schema))</details>"
        }.joined(separator: "\n")
    }

    func endpoint(_ e: Endpoint) -> String {
        reference ? referenceEndpoint(e) : compactEndpoint(e)
    }

    func referenceEndpoint(_ e: Endpoint) -> String {
        var out = "<section class=\"op\" id=\"\(esc(e.operationID))\">"
        out += "<div class=\"line\"><span class=\"\(verbClass(e))\">\(e.verb.rawValue)</span><code class=\"path\">\(esc(e.path))</code></div>"
        out += "<h3>\(esc(e.summary))</h3>"
        out += description.text(e.detail).split(separator: "\n").map { "<p>\(esc(String($0)))</p>" }.joined()
        if let tool = e.mcpTool { out += "<p class=\"meta\">MCP tool <code>\(esc(tool))</code></p>" }
        if !e.parameters.isEmpty {
            out += "<h4>Parameters</h4><table>" + e.parameters.map {
                let text = description.text($0.description ?? $0.schema.summary ?? "")
                return "<tr><td><code>\(esc($0.name))</code></td><td class=\"dim\">\($0.location.rawValue)</td><td class=\"dim\">\(esc($0.schema.typeName))</td><td>\(esc(text))</td></tr>"
            }.joined() + "</table>"
        }
        if let body = e.body.first(where: { $0.mediaType == "application/json" }), case .ref(let name, _) = body.schema, let schema = description.component(name) {
            out += "<h4>Body <a href=\"#schema-\(esc(name))\">\(esc(name))</a></h4>\(fields(schema))"
        }
        let primary = e.responses.first { $0.component == nil }
        let reply: String
        if primary?.content.first?.mediaType == "image/png" {
            reply = "PNG image"
        } else {
            reply = primary?.content.first.map { "<a href=\"#schema-\(esc($0.schema.typeName))\">\(esc($0.schema.typeName))</a>" } ?? ""
        }
        let errors = e.responses.filter { $0.component != nil && !description.commonResponses.contains($0.status) }.map { String($0.status) }
        let errorText = errors.isEmpty ? "" : "<span class=\"dim\">  \u{00B7}  errors \(errors.joined(separator: ", "))</span>"
        out += "<h4>Reply</h4><p>\(primary?.status ?? 200) \(reply)\(errorText)</p>"
        for snippet in description.curl(e, port: port) { out += "<pre>\(esc(snippet.command))</pre>" }
        return out + "</section>"
    }

    func compactEndpoint(_ e: Endpoint) -> String {
        var out = "<section class=\"op\" id=\"\(esc(e.operationID))\">"
        out += "<div class=\"line\"><span class=\"\(verbClass(e))\">\(e.verb.rawValue)</span>"
        out += "<code class=\"path\">\(esc(e.path))</code><span class=\"summary\">\(esc(e.summary))</span></div>"
        out += "<p>\(esc(e.detail))\(e.authenticated ? "" : " <em>No token needed.</em>")</p>"
        if !e.parameters.isEmpty {
            out += "<h4>Parameters</h4><table>"
            for p in e.parameters {
                out += "<tr><td><code>\(esc(p.name))</code></td><td>\(p.location.rawValue)\(p.required ? ", required" : "")</td>"
                out += "<td>\(esc(p.schema.typeName))</td><td>\(esc(p.description ?? p.schema.summary ?? ""))</td></tr>"
            }
            out += "</table>"
        }
        if !e.body.isEmpty {
            out += "<h4>Request body</h4>"
            for c in e.body { out += "<p><code>\(esc(c.mediaType))</code> \(link(c.schema))</p>" }
        }
        out += "<h4>Responses</h4><table>"
        for r in e.responses {
            let types = r.content.map { "<code>\(esc($0.mediaType))</code> \(link($0.schema))" }.joined(separator: "<br>")
            out += "<tr><td>\(r.status)</td><td>\(esc(r.description))</td><td>\(types)</td></tr>"
        }
        out += "</table>"
        for snippet in description.curl(e, port: port) {
            out += "<h4>\(snippet.title.isEmpty ? "Example" : "Example: " + esc(snippet.title))</h4><pre>\(esc(snippet.command))</pre>"
        }
        if let example = description.responseExample(e) {
            out += "<details><summary>Response example</summary><pre>\(esc(example))</pre></details>"
        }
        return out + "</section>"
    }

    func link(_ s: Schema) -> String {
        switch s {
        case .ref(let name, _): "<a href=\"#schema-\(esc(name))\">\(esc(name))</a>"
        case .array(.ref(let name, _), _): "array of <a href=\"#schema-\(esc(name))\">\(esc(name))</a>"
        default: esc(s.typeName)
        }
    }

    func fields(_ s: Schema) -> String {
        if reference {
            let rows = s.fields(in: description).map { f -> String in
                let type: String
                if case .ref(let name, _) = f.schema { type = "<a href=\"#schema-\(esc(name))\">\(esc(name))</a>" } else { type = esc(f.schema.typeName) }
                let text = esc(description.text(f.schema.summary ?? "")).replacingOccurrences(of: "\n", with: "<br>")
                return "<tr><td><code>\(esc(f.name))</code>\(f.required ? "" : " <span class=\"dim\">optional</span>")</td><td class=\"dim\">\(type)</td><td>\(text)</td></tr>"
            }
            return "<table>\(rows.joined())</table>"
        }
        let rows = s.fields(in: description).map { f in
            "<tr><td><code>\(esc(f.name))</code>\(f.required ? "" : " <span class=\"opt\">optional</span>")</td><td>\(link(f.schema))</td><td>\(esc(f.schema.summary ?? ""))</td></tr>"
        }
        return "<p>\(esc(s.summary ?? ""))</p><table>\(rows.joined())</table>"
    }
}
#endif
