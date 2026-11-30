import FermiumAPI
import Foundation

enum PeelGoodSample {
    enum Limits {
        static let fits = ["fill", "fit-page", "direct", "cover"]
        static let inks = ["auto", "crisp", "photo", "halftone"]
        static let rotations = ["auto", "none", "cw", "ccw"]
        static let darkness = -30...30
        static let printSpeed = 1...14
        static let copies = 1...100
        static let apiMaxFiles = 10
        static let apiMaxFileBytes = 25 * 1024 * 1024
        static let apiMaxLabels = 50
        static let fitDescription = "Placement. fill: trims white margins and enlarges (or shrinks) the label to the edges; fit-page: prints the whole page as designed: no trim, never scaled up, scaled down only to fit, centred; direct: physical size, 1 mm on the page is 1 mm on the label (times scale): no trim, no auto-scaling, turned only to match the label's orientation, centred; what falls off the label is clipped and reported; cover: trims white margins and covers the label, cutting off what overflows. A value given here wins over the matching rule's, which wins over the printer's setting. Defaults to the printer's setting (fill unless changed). Older names still work: fit means fill, as-is means fit-page."
        static let scaleDescription = "Direct placement only: percent of physical size, 25 to 400. 100 prints 1 mm on the page as 1 mm on the label; 95 or 105 nudge it smaller or bigger. A value given here wins over the matching rule's, which wins over the printer's setting (100 unless changed)."
        static let snapDescription = "Fit barcodes to the printer's dot grid (default true): bars become whole dots, and the label ends up at most 5% smaller than without snapping. false prints codes at the size the placement gives them. A value given here wins over the matching rule's."
    }

    enum Example {
        static func json(_ text: String) -> JSONValue { JSONValue(parsing: text)! }
        static let health = json(#"{"http":true,"mcp":true,"port":47311,"status":"ok","version":"0.1"}"#)
        static let printer = json(#"{"displayName":"MUNBYN ITPP941AP","fit":"fill","ink":"auto","isDefault":true,"isLabelPrinter":true,"model":"MUNBYN ITPP941AP-AirPrint","name":"MUNBYN_ITPP941AP","size":"4x6","state":"idle"}"#)
        static let size = json(#"{"current":true,"display":"4 × 6 in","heightInches":6,"size":"4x6","source":"printer","supported":true,"widthInches":4}"#)
        static let job = json(#"{"action":"countdown","codesFound":2,"codesMissing":[],"codesVerified":2,"copies":1,"created":"2026-10-29T18:53:20Z","files":["order-1234-label.pdf"],"id":"6F1C2A8E-3B7D-4E51-9C0A-2D4E5F6A7B8C","labelDetails":[{"codes":[{"payload":"1Z999AA10123456784","scannable":true,"severity":"ok","symbology":"QR"}],"fit":"fill","index":0,"ink":"crisp","placement":"fill, trimmed (trimmed to content), 100.0%, not turned","rotated":false,"scalePercent":100,"trimmed":true,"warnings":[]},{"codes":[{"payload":"1Z999AA10123456784","scannable":true,"severity":"ok","symbology":"QR"}],"fit":"fill","index":1,"ink":"crisp","placement":"fill, trimmed (trimmed to content), 100.0%, not turned","rotated":false,"scalePercent":100,"trimmed":true,"warnings":[]}],"labels":2,"printer":"MUNBYN_ITPP941AP","printerJobID":"MUNBYN_ITPP941AP-42","rule":"Everything else","size":"4x6","source":"upload","status":"printed","warnings":[]}"#)
        static let preview = json(#"{"action":"countdown","codesFound":1,"codesMissing":[],"codesVerified":1,"copies":1,"images":[{"codes":[{"payload":"1Z999AA10123456784","scannable":true,"severity":"ok","symbology":"QR"}],"fit":"fill","height":1218,"index":0,"ink":"crisp","placement":"fill, trimmed (trimmed to content), 100.0%, not turned","png":"UE5H4oCm","rotated":false,"scalePercent":100,"trimmed":true,"warnings":[],"width":812}],"labels":1,"printer":"MUNBYN_ITPP941AP","rule":"Everything else","size":"4x6","warnings":[]}"#)
        static let error = json(#"{"error":{"code":"printer_not_found","message":"Printer Zebra not found."}}"#)
    }

    static func param(name: String, location: Parameter.Location, required: Bool, schema: Schema, example: String) -> Parameter {
        Parameter(name: name, location: location, required: required, schema: schema, example: example, description: schema.summary)
    }

    static let authHeader = #"-H "Authorization: Bearer $(cat ~/Library/Application\ Support/Peel\ Good/token)""#

    static func sample(verb: Verb, path: String, operationID: String, tag: String, summary: String, detail: String,
                       parameters: [Parameter] = [], body: [Content] = [], bodyRequired: Bool = false,
                       responses: [Response], authenticated: Bool = true) -> Endpoint {
        var e = Endpoint(verb: verb, path: path, operationID: operationID, tag: tag, summary: summary, detail: detail,
                         parameters: parameters, body: body, bodyRequired: bodyRequired, responses: responses, authenticated: authenticated)
        let url = "http://127.0.0.1:47311" + e.examplePath
        switch operationID {
        case "print":
            e.snippets = [
                Snippet(title: "Upload", command: "curl -s \(authHeader) -F file=@label.pdf -F size=4x6 \(url)"),
                Snippet(title: "Raw body", command: "curl -s \(authHeader) -H 'Content-Type: application/pdf' --data-binary @label.pdf '\(url)?size=4x6&filename=label.pdf'"),
            ]
        case "preview":
            e.snippets = [
                Snippet(title: "PNG", command: "curl -s \(authHeader) -F file=@label.pdf -o preview.png '\(url)?format=png&index=0'"),
                Snippet(title: "JSON", command: "curl -s \(authHeader) -F file=@label.pdf \(url)"),
            ]
        default:
            break
        }
        return e
    }


        static let labelInfoFields: [Field] = [
        Field("index", .integer(), required: true),
        Field("ink", .string("The ink used. Auto picks one per label.", values: Limits.inks.filter { $0 != "auto" }), required: true),
        Field("scalePercent", .number("Source to label scale."), required: true),
        Field("rotated", .boolean(), required: true),
        Field("fit", .string("The placement used.", values: Limits.fits)),
        Field("clippedMM", .ref("Clip")),
        Field("trimmed", .boolean("White margins were cut off. Never in fit-page or direct.")),
        Field("placement", .string("Mode, trim, scale and rotation in words, for example \"direct, whole page, no trim, 100.0%, turned clockwise, clipped 3.0 mm left/right, 3.0 mm top/bottom\".")),
        Field("codes", .array(.ref("Code")), required: true),
        Field("warnings", .array(.string()), required: true),
    ]

    static let components: [(String, Schema)] = [
        ("Health", .object([
            Field("status", .string("Always ok.", values: ["ok"]), required: true),
            Field("version", .string("App version."), required: true),
            Field("http", .boolean("HTTP API is on."), required: true),
            Field("mcp", .boolean("MCP server is on."), required: true),
            Field("port", .integer("Port the server listens on."), required: true),
        ])),
        ("Printer", .object([
            Field("name", .string("CUPS queue name. Use it to address the printer."), required: true),
            Field("displayName", .string("Name shown in the app."), required: true),
            Field("model", .string("Make and model."), required: true),
            Field("isDefault", .boolean("The default printer."), required: true),
            Field("isLabelPrinter", .boolean("A 4 in thermal printer (prints 1-bit labels)."), required: true),
            Field("state", .string(values: ["idle", "printing", "stopped", "unknown"]), required: true),
            Field("size", .string("Current label size, width x height in inches."), required: true),
            Field("fit", .string(values: Limits.fits), required: true),
            Field("ink", .string(values: Limits.inks), required: true),
            Field("scale", .number("Direct placement's scale, in percent.")),
            Field("darkness", .integer("Zebra only, when set: added to the printer's own darkness for Peel Good's labels (^MD).",
                                       min: Limits.darkness.lowerBound, max: Limits.darkness.upperBound)),
            Field("printSpeed", .integer("Zebra only, when set: print speed for Peel Good's labels, in/s (^PR).",
                                         min: Limits.printSpeed.lowerBound, max: Limits.printSpeed.upperBound)),
        ])),
        ("Clip", .object([
            Field("left", .number("mm"), required: true),
            Field("right", .number("mm"), required: true),
            Field("top", .number("mm"), required: true),
            Field("bottom", .number("mm"), required: true),
        ], "How far the page runs off each edge of the label, in mm, as the label prints. Absent when nothing is clipped.")),
        ("Size", .object([
            Field("size", .string("Width x height in inches. Pass this as size."), required: true),
            Field("display", .string("Size as shown in the app."), required: true),
            Field("widthInches", .number(), required: true),
            Field("heightInches", .number(), required: true),
            Field("source", .string("Reported by the printer, or a standard roll size.", values: ["printer", "catalog"]), required: true),
            Field("supported", .boolean("The printer can print this size."), required: true),
            Field("reason", .string("Why the size isn't supported.")),
            Field("current", .boolean("The size set for this printer."), required: true),
        ])),
        ("PrintUpload", .object([
            Field("file", .array(.string(format: "binary")), required: true),
            Field("printer", .string()),
            Field("size", .string()),
            Field("fit", .string(Limits.fitDescription, values: Limits.fits)),
            Field("scale", .number(Limits.scaleDescription)),
            Field("rotate", .string("auto turns the page when the placement needs it; none keeps it as drawn.", values: Limits.rotations)),
            Field("ink", .string(values: Limits.inks)),
            Field("snap", .boolean(Limits.snapDescription)),
            Field("copies", .integer(min: Limits.copies.lowerBound, max: Limits.copies.upperBound)),
        ], "Up to \(Limits.apiMaxFiles) files, each sent as a part named file, up to \(Limits.apiMaxFileBytes / 1_048_576) MB each and \(Limits.apiMaxLabels) pages in all. Every page of every file prints.")),
        ("Code", .object([
            Field("symbology", .string("QR, Code128, DataMatrix, and so on."), required: true),
            Field("payload", .string(), required: true),
            Field("scannable", .boolean("Still decodes from the finished label."), required: true),
            Field("severity", .string(values: ["ok", "caution", "error"])),
            Field("message", .string()),
        ])),
        ("Job", .object([
            Field("id", .string(format: "uuid"), required: true),
            Field("created", .string(format: "date-time"), required: true),
            Field("source", .string("Files sent with the request.", values: ["upload"]), required: true),
            Field("status", .string("waiting: still counting down, or waiting for Print in the preview, when the reply was sent. List jobs to see how it ended.",
                                    values: ["printed", "cancelled", "failed", "waiting"]), required: true),
            Field("files", .array(.string()), required: true),
            Field("printer", .string(), required: true),
            Field("size", .string(), required: true),
            Field("copies", .integer(), required: true),
            Field("labels", .integer("Labels per copy: one per page."), required: true),
            Field("codesFound", .integer("Barcodes and QR codes found on the source."), required: true),
            Field("codesVerified", .integer("Codes that still scan on the label."), required: true),
            Field("codesMissing", .array(.string(), "Payloads of codes that won't scan."), required: true),
            Field("warnings", .array(.string()), required: true),
            Field("printerJobID", .string("Job id from the print system.")),
            Field("error", .string()),
            Field("rule", .string("The rule that matched, or Everything else.")),
            Field("action", .string("countdown: prints after the countdown unless cancelled. review: waits for Print in the preview.",
                                    values: ["countdown", "review"])),
            Field("labelDetails", .array(.ref("LabelInfo"), "Per label, once composed.")),
        ])),
        ("LabelInfo", .object(labelInfoFields)),
        ("LabelPreview", .object(labelInfoFields + [
            Field("width", .integer("Pixels at printer resolution."), required: true),
            Field("height", .integer(), required: true),
            Field("png", .string("PNG image, base64.", format: "byte"), required: true),
        ])),
        ("Preview", .object([
            Field("printer", .string(), required: true),
            Field("size", .string(), required: true),
            Field("rule", .string("The rule that matched, or Everything else.")),
            Field("copies", .integer(), required: true),
            Field("action", .string("What printing would do.", values: ["countdown", "review"]), required: true),
            Field("labels", .integer(), required: true),
            Field("codesFound", .integer(), required: true),
            Field("codesVerified", .integer(), required: true),
            Field("codesMissing", .array(.string()), required: true),
            Field("warnings", .array(.string()), required: true),
            Field("images", .array(.ref("LabelPreview")), required: true),
        ])),
        ("Error", .object([
            Field("error", .object([
                Field("code", .string("Stable code, for example printer_not_found."), required: true),
                Field("message", .string(), required: true),
            ]), required: true),
        ])),
    ]

    static func component(_ name: String) -> Schema? { components.first { $0.0 == name }?.1 }


    static func json(_ schema: Schema, _ example: JSONValue?) -> Content {
        Content(mediaType: "application/json", schema: schema, example: example)
    }

    static func ok(_ description: String, _ schema: Schema, _ example: JSONValue) -> Response {
        Response(status: 200, description: description, content: [json(schema, example)])
    }

    static func error(_ status: Int, _ description: String) -> Response {
        Response(status: status, description: description, content: [json(.ref("Error"), Example.error)])
    }

    static let printBody: [Content] = [
        Content(mediaType: "multipart/form-data", schema: .ref("PrintUpload"), example: nil),
        Content(mediaType: "application/pdf", schema: .string("The file itself. Options go in the query.", format: "binary"), example: nil),
        Content(mediaType: "image/*", schema: .string("PNG, JPEG, SVG, TIFF, GIF or HEIC. Options go in the query.", format: "binary"), example: nil),
    ]
    static let optionParameters: [Parameter] = [
        param(name: "printer", location: .query, required: false, schema: .string("Queue name or display name. Defaults to the default printer set in Peel Good Inc."), example: "MUNBYN_ITPP941AP"),
        param(name: "size", location: .query, required: false, schema: .string("Label size like 4x6, 2.25x1.25 or 100x150mm. Defaults to the printer's size."), example: "4x6"),
        param(name: "fit", location: .query, required: false, schema: .string(Limits.fitDescription, values: Limits.fits), example: "fit-page"),
        param(name: "scale", location: .query, required: false, schema: .number(Limits.scaleDescription), example: "100"),
        param(name: "rotate", location: .query, required: false, schema: .string("auto turns the page when the placement needs it; none keeps it as drawn.", values: Limits.rotations), example: "auto"),
        param(name: "ink", location: .query, required: false, schema: .string(values: Limits.inks), example: "auto"),
        param(name: "snap", location: .query, required: false, schema: .boolean(Limits.snapDescription), example: "true"),
        param(name: "copies", location: .query, required: false, schema: .integer(min: Limits.copies.lowerBound, max: Limits.copies.upperBound), example: "1"),
        param(name: "filename", location: .query, required: false, schema: .string("Name for a raw body, shown in jobs."), example: "label.pdf"),
    ]

    static let uploadErrors = [error(400, "Bad options, no file, or a path instead of a file."), error(404, "No such printer."),
                                       error(413, "Too many files or pages, or a file is too large."), error(415, "Not a PDF, SVG or image."),
                                       error(422, "Unreadable file or unsupported size."), error(429, "Too many requests. Wait for Retry-After seconds.")]

    static let common = [error(401, "Missing or wrong token."), error(403, "Request from a browser or another host.")]

    static let endpoints: [Endpoint] = [
        sample(verb: .get, path: "/v1/health", operationID: "health", tag: "Status", summary: "Check the server",
                 detail: "Returns ok while Peel Good Inc. is running.",
                 responses: [ok("Server is running.", .ref("Health"), Example.health)] + common),
        sample(verb: .get, path: "/v1/printers", operationID: "listPrinters", tag: "Printers", summary: "List printers",
                 detail: "Printers that can take a 4x6 label or smaller, label printers first.",
                 responses: [ok("Printers.", .array(.ref("Printer")), .array([Example.printer]))] + common),
        sample(verb: .get, path: "/v1/printers/{name}/sizes", operationID: "listSizes", tag: "Printers", summary: "List label sizes",
                 detail: "The printer's presets plus standard roll sizes, each marked supported or not.",
                 parameters: [param(name: "name", location: .path, required: true,
                                        schema: .string("Queue name or display name."), example: "MUNBYN_ITPP941AP")],
                 responses: [ok("Sizes.", .array(.ref("Size")), .array([Example.size])), error(404, "No such printer.")] + common),
        sample(verb: .post, path: "/v1/print", operationID: "print", tag: "Printing", summary: "Print a file",
                 detail: "Prints files sent with the request, as multipart form data or as the raw body. Every page of every file prints. It goes through the rules (How it arrives: From another app) and the popover like a dropped file: the countdown can be cancelled, and when Before printing is Show preview, or a rule shows the preview or asks, it waits for Print. The reply comes when the job ends, or after 120 seconds with status waiting. Files on this Mac, the clipboard and reprinting aren't available over HTTP.",
                 parameters: optionParameters,
                 body: printBody, bodyRequired: true,
                 responses: [ok("The job ended: printed or cancelled.", .ref("Job"), Example.job),
                             Response(status: 202, description: "Still waiting after 120 seconds. List jobs later to see how it ended.",
                                      content: [json(.ref("Job"), Example.job)])] + uploadErrors
                     + [error(500, "The print system refused the job.")] + common),
        sample(verb: .post, path: "/v1/preview", operationID: "preview", tag: "Printing", summary: "Preview labels",
                 detail: "Same input as print. Returns each label as it would print, with the codes found and whether they still scan. Nothing prints.",
                 parameters: [
                     param(name: "format", location: .query, required: false,
                               schema: .string("json returns every label as base64; png returns one image.", values: ["json", "png"]), example: "png"),
                     param(name: "index", location: .query, required: false,
                               schema: .integer("Label to return as PNG, from 0.", min: 0), example: "0"),
                 ] + optionParameters,
                 body: printBody, bodyRequired: true,
                 responses: [Response(status: 200, description: "Preview.", content: [
                     json(.ref("Preview"), Example.preview),
                     Content(mediaType: "image/png", schema: .string(format: "binary"), example: nil),
                 ])] + uploadErrors + common),
        sample(verb: .get, path: "/v1/jobs", operationID: "listJobs", tag: "Printing", summary: "List recent jobs",
                 detail: "Jobs printed from HTTP uploads since Peel Good Inc. opened, newest first.",
                 responses: [ok("Jobs.", .array(.ref("Job")), .array([Example.job]))] + common),
        sample(verb: .get, path: "/openapi.json", operationID: "openAPI", tag: "Docs", summary: "Get this document",
                 detail: "The OpenAPI 3.1 description of this API. No token needed.",
                 responses: [Response(status: 200, description: "OpenAPI document.",
                                      content: [Content(mediaType: "application/json", schema: .object([]), example: nil)])],
                 authenticated: false),
    ]

    static let description = APIDescription(
        title: "Peel Good Inc.",
        docsTitle: "Peel Good Inc. API",
        version: "dev",
        summary: "Print shipping labels from other apps on this Mac. The server only listens on 127.0.0.1. Send the token from ~/Library/Application Support/Peel Good/token as a bearer token. Requests with an Origin header are refused. Only files sent with a request can print.",
        tokenPath: "~/Library/Application Support/Peel Good/token",
        bearerDescription: "Contents of ~/Library/Application Support/Peel Good/token.",
        endpoints: endpoints,
        components: components
    )

    static func intro(port: Int) -> String {
        let base = "http://127.0.0.1:\(port)"
        return """
        <p>Version dev. Listens on <code>\(base)</code> only.</p>
        <p>Every request except this page and <a href="/openapi.json">openapi.json</a> needs the token in
        <code>~/Library/Application Support/Peel Good/token</code>:</p>
        <pre>curl -s -H &quot;Authorization: Bearer $(cat ~/Library/Application\\ Support/Peel\\ Good/token)&quot; \(base)/v1/health</pre>
        <p>Only files sent with a request print: up to \(Limits.apiMaxFiles) files of \(Limits.apiMaxFileBytes / 1_048_576) MB,
        \(Limits.apiMaxLabels) pages in all, and 30 prints or previews a minute.
        Files on this Mac, the clipboard and reprinting aren't available over HTTP.</p>
        <p>Requests with an <code>Origin</code> header are refused, so web pages can't call the API.
        MCP clients connect to <code>\(base)/mcp</code> with the same token.</p>
        """
    }
}
