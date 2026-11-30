import FermiumAPI
import Foundation

enum WallboardSample {
    enum Limits {
        static let maxSide = 8
        static let maxPages = 10
        static let maxText = 500
        static let maxTitle = 120
        static let maxButtons = 3
    }

    struct Query {
        var name: String
        var schema: Schema
    }

    static let pathExamples = ["wall": "w2", "tile": "t1", "message": "m1", "host": "orders.example.com"]
    static let pathParameterDescriptions = ["wall": "Wall id, like w2", "tile": "Tile id, like t3", "message": "Message id, like m2", "host": "Host name, like orders.example.com"]
    static let authHeader = #"-H "Authorization: Bearer $(cat ~/Library/Application\ Support/Wallboard/token)""#

    static func legacyLines(_ text: String) -> String {
        var t = text.replacingOccurrences(of: " \u{2014} ", with: ", ").replacingOccurrences(of: "\u{2014}", with: ", ")
            .replacingOccurrences(of: " \u{2013} ", with: ", ").replacingOccurrences(of: "\u{2013}", with: "-")
        t = t.replacingOccurrences(of: ". ", with: "\n").replacingOccurrences(of: ".\n", with: "\n")
        while t.hasSuffix(".") && !t.hasSuffix("..") { t.removeLast() }
        return t.split(separator: "\n", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
    }

    static func operationID(tool: String, path: String) -> String {
        switch (tool, path) {
        case ("screenshot", "/v1/screenshot"): "screenshot_primary_wall"
        case ("screenshot", "/v1/walls/{wall}/screenshot"): "screenshot_wall"
        case ("screenshot", _): "screenshot_tile"
        case ("dismiss_message", "/v1/messages"): "dismiss_all_messages"
        default: tool
        }
    }

    static func legacy(method: String, path: String, tool: String, tag: String, summary: String, detail: String,
                       query: [Query] = [], body: String? = nil, status: Int = 200, response: Schema? = nil,
                       png: Bool = false, errors: [Int] = [], example: String? = nil) -> FermiumAPI.Endpoint {
        var parameters = path.split(separator: "/").filter { $0.hasPrefix("{") }.map { String($0.dropFirst().dropLast()) }.map {
            Parameter(name: $0, location: .path, required: true, schema: .string(), description: pathParameterDescriptions[$0] ?? $0)
        }
        parameters += query.map { Parameter(name: $0.name, location: .query, schema: $0.schema) }
        var responses: [Response] = []
        if png {
            responses.append(Response(status: 200, description: "PNG image", content: [Content(mediaType: "image/png", schema: .string(mediaType: "image/png"))]))
        } else if let response {
            responses.append(Response(status: status, description: summary, content: [Content(mediaType: "application/json", schema: response)]))
        }
        responses += errors.map { Response.shared($0) }
        var content: [Content] = []
        if let body {
            content = [Content(mediaType: "application/json", schema: .ref(body), example: example.flatMap { JSONValue(parsing: $0) })]
        }
        var e = FermiumAPI.Endpoint(verb: Verb(rawValue: method)!, path: path, operationID: operationID(tool: tool, path: path), tag: tag,
                                    summary: summary, detail: detail, parameters: parameters, body: content, bodyRequired: body != nil,
                                    responses: responses, mcpTool: tool)
        if png {
            e.snippets = [Snippet(command: "curl -s \(authHeader) -o wall.png http://127.0.0.1:47320\(e.examplePath(fallback: pathExamples))")]
        }
        return e
    }

    static let positions = ["top-left", "top-right", "bottom-left", "bottom-right", "center"]
    static let sizes = ["small", "medium", "large"]

    static let placement: [Field] = [
        Field("row", .integer("Top row, from 0. Give it with col", min: 0)),
        Field("col", .integer("Left column, from 0. Give it with row", min: 0)),
        Field("row_span", .integer("Rows the tile covers. Default 1", min: 1, max: Limits.maxSide)),
        Field("col_span", .integer("Columns the tile covers. Default 1", min: 1, max: Limits.maxSide)),
    ]

    static let tileOptions: [Field] = [
        Field("urls", .array(.string(), "Several pages for a slideshow, up to \(Limits.maxPages). Use instead of url")),
        Field("interval", .number("Seconds each slideshow page shows, 3 to 86400. Default 30", min: 3, max: 86400)),
        Field("label", .string("A short caption on an empty tile, bottom left. null removes it", nullable: true)),
        Field("refresh", .secondsOrWord("Seconds between reloads, 5 to 86400, or off. Default from Settings", word: "off")),
        Field("refresh_on_show", .boolean("Reload when the wall shows again after Hide. Default false")),
        Field("retry_after", .number("Seconds between retries when the page won't load, 5 to 3600. Default from Settings", min: 5, max: 3600)),
        Field("close_after_error", .secondsOrWord("Seconds a page may keep failing before the tile closes, or never. Default from Settings", word: "never")),
        Field("headers", .ref("HeaderValues", "Headers the tile sends with each page load. Wallboard keeps the values in the Keychain and shows only the names")),
        Field("cookies", .ref("CookieValues", "Cookies set for the page's host before it loads. Kept in the Keychain")),
    ]

    static let components: [(String, Schema)] = [
        ("Health", .object([
            Field("status", .string("Always ok", values: ["ok"]), required: true),
            Field("version", .string("App version"), required: true),
            Field("http", .boolean("HTTP API is on"), required: true),
            Field("mcp", .boolean("MCP server is on"), required: true),
            Field("port", .integer(), required: true),
        ])),
        ("Error", .object([
            Field("error", .object([
                Field("code", .string("A stable code, like no_tile or occupied"), required: true),
                Field("message", .string("What went wrong and what to do"), required: true),
            ]), required: true),
        ])),
        ("Tile", .object([
            Field("id", .string("Like t3. Unique across walls"), required: true),
            Field("wall", .string("The wall it's on"), required: true),
            Field("wall_online", .boolean("Its wall's display is connected"), required: true),
            Field("url", .string("The first page, null for an empty tile", nullable: true), required: true),
            Field("urls", .array(.string(), "Every page; more than one makes a slideshow"), required: true),
            Field("interval", .number("Seconds per slideshow page", nullable: true), required: true),
            Field("label", .string(nullable: true), required: true),
            Field("refresh", .number("Seconds between reloads, null when off", nullable: true), required: true),
            Field("refresh_on_show", .boolean(), required: true),
            Field("retry_after", .number(), required: true),
            Field("close_after_error", .number("null for never", nullable: true), required: true),
            Field("row", .integer(), required: true),
            Field("col", .integer(), required: true),
            Field("row_span", .integer(), required: true),
            Field("col_span", .integer(), required: true),
            Field("created_at", .string(format: "date-time"), required: true),
            Field("expires_at", .string(format: "date-time")),
            Field("expires_in", .integer("Seconds left. Frozen while paused")),
            Field("messages", .array(.string(), "Ids of the messages on this tile"), required: true),
            Field("title", .string("The page's title")),
            Field("loading", .boolean("A page is loading out of sight"), required: true),
            Field("loaded_at", .string(format: "date-time")),
            Field("page", .integer("Slideshow page showing, from 0")),
            Field("showing", .string("Slideshow page URL showing")),
            Field("error", .ref("TileError", "While the page won't load")),
            Field("reflowed", .boolean("On create_tile: the other tiles moved to make room")),
            Field("removed", .array(.string(), "On merge: tiles the merge removed")),
            Field("credentials", .ref("CredentialNames", "The tile's own headers and cookies, names only"), required: true),
            Field("permanent", .boolean("Set by people in Settings > Tiles. It never expires and agents can't change, move or remove it; they can put messages on it"), required: true),
            Field("order", .integer("A permanent tile's place: the reflow lays permanent tiles out first, in this order")),
        ])),
        ("PermanentTile", .object([
            Field("id", .string("Like p1, also the tile's id on the wall"), required: true),
            Field("urls", .array(.string()), required: true),
            Field("interval", .number("Seconds per slideshow page", nullable: true), required: true),
            Field("label", .string(nullable: true), required: true),
            Field("refresh", .number("Seconds between reloads, null for off", nullable: true), required: true),
            Field("wall", .string("The wall it lives on; null means the primary wall", nullable: true)),
        ])),
        ("CredentialNames", .object([
            Field("headers", .array(.string(), "Header names"), required: true),
            Field("cookies", .array(.string(), "Cookie names"), required: true),
        ], "Names only: Wallboard never returns the values")),
        ("Credential", .object([
            Field("host", .string("The host and its subdomains"), required: true),
            Field("headers", .array(.string(), "Header names"), required: true),
            Field("cookies", .array(.string(), "Cookie names"), required: true),
        ], "Names only: Wallboard never returns the values")),
        ("CredentialList", .object([Field("credentials", .array(.ref("Credential")), required: true)])),
        ("HeaderValues", .object([], "An object of header names and string values, like CF-Access-Client-Id and CF-Access-Client-Secret for a Cloudflare Access service token")),
        ("CookieValues", .object([], "An object of cookie names and values, or a list of {name, value, domain, path}")),
        ("SetCredential", .object([
            Field("headers", .ref("HeaderValues")),
            Field("cookies", .ref("CookieValues")),
        ], "Give headers, cookies or both. They replace what the host had")),
        ("RemovedCredential", .object([Field("removed", .string("The host"), required: true)])),
        ("TileError", .object([
            Field("headline", .string("Like Error 404, Timeout or Refused"), required: true),
            Field("detail", .string("Plain words, like Not found"), required: true),
            Field("status", .integer("HTTP status, when the server answered", nullable: true), required: true),
            Field("since", .string("When it started failing", format: "date-time"), required: true),
            Field("attempts", .integer(), required: true),
            Field("retry_in", .integer("Seconds to the next try")),
            Field("closes_in", .integer("Seconds until the tile closes if it keeps failing")),
        ])),
        ("ClosedTile", .object([
            Field("id", .string(), required: true),
            Field("urls", .array(.string()), required: true),
            Field("label", .string(nullable: true), required: true),
            Field("closed_by", .string(values: ["expired", "removed", "failed", "merged", "cleared"]), required: true),
            Field("detail", .string("Why, for failed and merged", nullable: true), required: true),
            Field("closed_at", .string(format: "date-time"), required: true),
        ])),
        ("Grid", .object([
            Field("rows", .integer(), required: true),
            Field("cols", .integer(), required: true),
            Field("free_slots", .integer(), required: true),
        ])),
        ("Wall", .object([
            Field("grid", .ref("Grid"), required: true),
            Field("paused", .boolean("Expiry is paused from the menu bar"), required: true),
            Field("visible", .boolean(), required: true),
            Field("display", .string(nullable: true), required: true),
            Field("size", .object([Field("width", .integer(), required: true), Field("height", .integer(), required: true)], "Points"), required: true),
            Field("tiles", .array(.ref("Tile")), required: true),
            Field("messages", .array(.ref("Message")), required: true),
            Field("recent_closed", .array(.ref("ClosedTile"), "The last 20 tiles that went, newest first"), required: true),
            Field("walls", .array(.ref("WallInfo"), "Every wall"), required: true),
        ])),
        ("Message", .object([
            Field("id", .string("Like m2"), required: true),
            Field("title", .string(nullable: true), required: true),
            Field("text", .string(), required: true),
            Field("tile", .string("null for the whole wall", nullable: true), required: true),
            Field("wall", .string("The wall it's on"), required: true),
            Field("position", .string(values: positions), required: true),
            Field("size", .string(values: sizes), required: true),
            Field("buttons", .array(.string()), required: true),
            Field("created_at", .string(format: "date-time"), required: true),
            Field("open", .boolean("Still showing"), required: true),
            Field("expires_in", .integer()),
            Field("closed_by", .string(values: ["button", "clicked", "dismissed", "expired", "tile_removed", "cleared"])),
            Field("closed_at", .string(format: "date-time")),
            Field("button", .string("The button someone pressed", nullable: true)),
            Field("button_index", .integer(nullable: true)),
        ])),
        ("MessageList", .object([
            Field("messages", .array(.ref("Message"), "Showing now, oldest first"), required: true),
            Field("recent", .array(.ref("Message"), "The last 20 that closed, newest first"), required: true),
        ])),
        ("Settings", .object([
            Field("display", .string("The primary wall's display. Changing it moves the primary wall there", nullable: true), required: true),
            Field("displays", .array(.string(), "Displays you can choose"), required: true),
            Field("start_at_login", .boolean(), required: true),
            Field("accessibility_allowed", .boolean("Wallboard can move other windows off its display. Only people allow it"), required: true),
            Field("default_expiry", .number("Seconds"), required: true),
            Field("default_refresh", .number("Seconds, null for off", nullable: true), required: true),
            Field("default_retry_after", .number("Seconds"), required: true),
            Field("default_close_after_error", .number("Seconds, null for never", nullable: true), required: true),
            Field("default_message_size", .string(values: sizes), required: true),
            Field("shortcut", .string("Like ⌃⌥⌘W, null for none", nullable: true), required: true),
            Field("http", .boolean("Only people change it"), required: true),
            Field("mcp", .boolean("Only people change it"), required: true),
            Field("port", .integer("Only people change it"), required: true),
            Field("settings_permission", .string("Let MCP change settings. Only people change it", values: ["off", "timed", "always"]), required: true),
            Field("settings_permission_until", .string("When a timed permission ends", format: "date-time")),
            Field("permanent_tiles", .array(.ref("PermanentTile"), "Tiles people keep on the wall, in order. Only people change them"), required: true),
            Field("walls", .array(.ref("WallInfo"), "Every wall. Only people choose which displays are walls"), required: true),
        ])),
        ("CreateTile", .object([
            Field("url", .string("http or https. localhost:3000 gets http:// added. Leave out for an empty tile")),
            Field("expires", .secondsOrTime("Seconds from now or an ISO 8601 time, at most 30 days. Default from Settings")),
            Field("wall", .string("Wall id, like w2. Leave out for the primary wall")),
        ] + placement + tileOptions)),
        ("UpdateTile", .object([Field("url", .string("A new page; it crossfades in"))] + placement + tileOptions)),
        ("ExtendTile", .object([
            Field("expires", .secondsOrTime("A new expiry: seconds from now or an ISO 8601 time")),
            Field("add_seconds", .number("Seconds to add", min: 0)),
        ], "Give expires or add_seconds")),
        ("SetGrid", .object([
            Field("rows", .integer(min: 1, max: Limits.maxSide), required: true),
            Field("cols", .integer(min: 1, max: Limits.maxSide), required: true),
            Field("wall", .string("Wall id, like w2. Leave out for the primary wall")),
        ])),
        ("MergeTiles", .object(placement.map { Field($0.name, $0.schema, required: true) } + [
            Field("tile", .string("The tile that takes the area, when several are inside. Wallboard removes the others")),
            Field("wall", .string("Wall id, like w2. Leave out for the primary wall")),
        ])),
        ("MoveTile", .object([
            Field("wall", .string("Wall id from list_walls"), required: true),
        ] + placement, "Without row and col the tile takes the first free slot")),
        ("WallInfo", .object([
            Field("id", .string("Like w1. Stays the same while the wall exists"), required: true),
            Field("name", .string("Its display's name"), required: true),
            Field("primary", .boolean("Calls without wall use this one"), required: true),
            Field("online", .boolean("Its display is connected. An offline wall keeps its tiles, and their clocks keep running"), required: true),
            Field("visible", .boolean(), required: true),
            Field("display", .string(), required: true),
            Field("grid", .ref("Grid"), required: true),
            Field("size", .object([Field("width", .integer(), required: true), Field("height", .integer(), required: true)], "Points"), required: true),
            Field("tiles", .integer(), required: true),
            Field("messages", .integer(), required: true),
        ])),
        ("WallList", .object([
            Field("walls", .array(.ref("WallInfo")), required: true),
            Field("primary", .string(), required: true),
        ])),
        ("SplitTile", .object([Field("tile", .string(), required: true)])),
        ("ShowMessage", .object([
            Field("text", .string("The body, up to \(Limits.maxText) characters")),
            Field("title", .string("Up to \(Limits.maxTitle) characters")),
            Field("tile", .string("Leave out for the whole wall")),
            Field("wall", .string("Without tile: the wall it covers. Leave out for the primary wall")),
            Field("position", .string("Default center: the middle of the tile, or of the wall", values: positions)),
            Field("size", .string("Default from Settings", values: sizes)),
            Field("buttons", .array(.string(), "Up to \(Limits.maxButtons) labels. A card with buttons closes only when someone presses one")),
            Field("expires", .secondsOrTime("Seconds from now or an ISO 8601 time. Leave out to keep it until someone closes it")),
        ], "Give text, title or both")),
        ("ChangeSettings", .object([
            Field("display", .string("A name from displays")),
            Field("start_at_login", .boolean()),
            Field("default_expiry", .number("Seconds, 60 to 30 days", min: 60)),
            Field("default_refresh", .secondsOrWord("Seconds, 5 to 86400, or off", word: "off")),
            Field("default_retry_after", .number("Seconds, 5 to 3600", min: 5, max: 3600)),
            Field("default_close_after_error", .secondsOrWord("Seconds, 10 to 7 days, or never", word: "never")),
            Field("default_message_size", .string(values: sizes)),
            Field("shortcut", .string("Like ⌃⌥⌘W or ctrl+opt+cmd+W, or null for none", nullable: true)),
        ], "Only the fields given change")),
        ("Removed", .object([
            Field("removed", .string("The tile id"), required: true),
            Field("grid", .ref("Grid"), required: true),
        ])),
        ("Cleared", .object([Field("removed", .integer("How many tiles went"), required: true)])),
        ("Dismissed", .object([Field("dismissed", .array(.string()), required: true)])),
        ("ScreenshotInfo", .object([], "The PNG itself; MCP adds its size")),
    ]

    

    static let endpoints: [FermiumAPI.Endpoint] = [
        legacy(method: "GET", path: "/v1/health", tool: "health", tag: "Status", summary: "Check the server",
                 detail: "Returns the version, the switches and the port", response: .ref("Health")),

        legacy(method: "GET", path: "/v1/walls", tool: "list_walls", tag: "Walls", summary: "List walls",
                 detail: "Returns every wall: one per display Wallboard takes over. Calls without wall use the primary one. A wall whose display is away keeps its tiles, and their clocks keep running",
                 response: .ref("WallList")),
        legacy(method: "GET", path: "/v1/walls/{wall}", tool: "get_wall", tag: "Walls", summary: "Get a wall",
                 detail: "Returns one wall", response: .ref("WallInfo"), errors: [404]),
        legacy(method: "GET", path: "/v1/tiles", tool: "list_tiles", tag: "Tiles", summary: "List tiles",
                 detail: "Returns every tile on every wall with its wall, time left and any error, the messages showing, and the tiles that went recently. wall limits it to one wall, and grid and size describe that wall or the primary one",
                 query: [Query(name: "wall", schema: .string("Wall id, like w2. Leave out for the primary wall"))], response: .ref("Wall")),
        legacy(method: "POST", path: "/v1/tiles/{tile}/move", tool: "move_tile", tag: "Tiles", summary: "Move a tile to another wall",
                 detail: "Keeps its id, expiry, messages and credentials. Permanent tiles belong to people and can't be moved",
                 body: "MoveTile", response: .ref("Tile"), errors: [400, 403, 404, 409], example: #"{"wall": "w2"}"#),
        legacy(method: "POST", path: "/v1/tiles", tool: "create_tile", tag: "Tiles", summary: "Create a tile",
                 detail: "Shows a page, a slideshow, or an empty tile. Without row and col the tile takes the first free slot; when the wall is full, the tiles reflow to make room. When the tile expires it fades out and the others fill the wall. A page that won't load never shows a browser error: the tile shows the error, retries and closes after close_after_error",
                 body: "CreateTile", status: 201, response: .ref("Tile"), errors: [400, 409],
                 example: #"{"url": "http://localhost:3000", "expires": 600}"#),
        legacy(method: "DELETE", path: "/v1/tiles", tool: "clear_wall", tag: "Tiles", summary: "Clear the wall",
                 detail: "Removes every tile and message from one wall, or from every wall without wall. Permanent tiles and the grid stay",
                 query: [Query(name: "wall", schema: .string("Wall id, like w2. Leave out for the primary wall"))], response: .ref("Cleared")),
        legacy(method: "GET", path: "/v1/tiles/{tile}", tool: "get_tile", tag: "Tiles", summary: "Get a tile",
                 detail: "Returns one tile", response: .ref("Tile"), errors: [404]),
        legacy(method: "PATCH", path: "/v1/tiles/{tile}", tool: "update_tile", tag: "Tiles", summary: "Change a tile",
                 detail: "Changes its pages, slideshow interval, label, refresh or error handling, or moves or resizes it. Only the fields given change. New pages crossfade in",
                 body: "UpdateTile", response: .ref("Tile"), errors: [400, 404, 409], example: #"{"urls": ["http://localhost:3000", "http://localhost:3001"], "interval": 20}"#),
        legacy(method: "DELETE", path: "/v1/tiles/{tile}", tool: "remove_tile", tag: "Tiles", summary: "Remove a tile",
                 detail: "Removes the tile and its messages. The others reflow unless you pass reflow=false",
                 query: [Query(name: "reflow", schema: .boolean("Default true"))], response: .ref("Removed"), errors: [404]),
        legacy(method: "POST", path: "/v1/tiles/{tile}/reload", tool: "reload_tile", tag: "Tiles", summary: "Reload a tile",
                 detail: "Loads the page again out of sight and crossfades it in", response: .ref("Tile"), errors: [404]),
        legacy(method: "POST", path: "/v1/tiles/{tile}/extend", tool: "extend_tile", tag: "Tiles", summary: "Extend a tile",
                 detail: "Sets a new expiry or adds seconds to it", body: "ExtendTile", response: .ref("Tile"), errors: [400, 404],
                 example: #"{"add_seconds": 300}"#),

        legacy(method: "GET", path: "/v1/grid", tool: "get_grid", tag: "Grid", summary: "Get the grid",
                 detail: "Returns the same as GET /v1/tiles", query: [Query(name: "wall", schema: .string("Wall id, like w2. Leave out for the primary wall"))], response: .ref("Wall")),
        legacy(method: "PUT", path: "/v1/grid", tool: "set_grid", tag: "Grid", summary: "Set the grid",
                 detail: "Sets rows and columns. Tiles keep their place where it still fits; the others move to free slots. Fails, changing nothing, if they can't all fit",
                 body: "SetGrid", response: .ref("Wall"), errors: [400, 409], example: #"{"rows": 2, "cols": 3}"#),
        legacy(method: "POST", path: "/v1/grid/merge", tool: "merge_tiles", tag: "Grid", summary: "Merge tiles",
                 detail: "Makes one tile cover an area. The area must hold whole tiles. With several inside, tile says which one stays",
                 body: "MergeTiles", response: .ref("Tile"), errors: [400, 409], example: #"{"row": 0, "col": 0, "row_span": 1, "col_span": 2, "tile": "t1"}"#),
        legacy(method: "POST", path: "/v1/grid/split", tool: "split_tile", tag: "Grid", summary: "Split a tile",
                 detail: "Makes a merged tile one slot again, at its top left", body: "SplitTile", response: .ref("Tile"), errors: [404]),

        legacy(method: "GET", path: "/v1/messages", tool: "list_messages", tag: "Messages", summary: "List messages",
                 detail: "Returns the messages showing and the last ones that closed, with how, on every wall or one",
                 query: [Query(name: "wall", schema: .string("Wall id, like w2. Leave out for the primary wall"))], response: .ref("MessageList")),
        legacy(method: "POST", path: "/v1/messages", tool: "show_message", tag: "Messages", summary: "Show a message",
                 detail: "Shows a small glass card over a tile or the whole wall, centred unless you pick a corner. A card without buttons closes on a click. A card with buttons closes when someone presses one; wait for the answer with GET /v1/messages/{message}/wait",
                 body: "ShowMessage", status: 201, response: .ref("Message"), errors: [400, 404, 409],
                 example: #"{"title": "Ship build 412?", "text": "All checks passed", "buttons": ["Ship", "Wait"]}"#),
        legacy(method: "DELETE", path: "/v1/messages", tool: "dismiss_message", tag: "Messages", summary: "Dismiss every message",
                 detail: "Closes every message on every wall, or on one", query: [Query(name: "wall", schema: .string("Wall id, like w2. Leave out for the primary wall"))], response: .ref("Dismissed")),
        legacy(method: "GET", path: "/v1/messages/{message}", tool: "get_message", tag: "Messages", summary: "Get a message",
                 detail: "Returns one message, open or closed. A closed one says how it closed and which button someone pressed",
                 response: .ref("Message"), errors: [404]),
        legacy(method: "DELETE", path: "/v1/messages/{message}", tool: "dismiss_message", tag: "Messages", summary: "Dismiss a message",
                 detail: "Closes one message", response: .ref("Dismissed"), errors: [404]),
        legacy(method: "GET", path: "/v1/messages/{message}/wait", tool: "wait_for_message", tag: "Messages", summary: "Wait for a message to close",
                 detail: "Holds the request until the message closes or timeout passes, then returns it. open is true if it timed out",
                 query: [Query(name: "timeout", schema: .number("Seconds, 0 to 300. Default 60", min: 0, max: 300))],
                 response: .ref("Message"), errors: [404]),

        legacy(method: "GET", path: "/v1/screenshot", tool: "screenshot", tag: "Screenshots", summary: "Screenshot the primary wall",
                 detail: "Returns a PNG of the primary wall, or the one wall names, message cards included. Wallboard draws cards flat: glass can't be captured",
                 query: [Query(name: "scale", schema: .number("Pixels per point, 0.25 to 2. Default 1", min: 0.25, max: 2)), Query(name: "wall", schema: .string("Wall id, like w2. Leave out for the primary wall"))], png: true, errors: [404, 409]),
        legacy(method: "GET", path: "/v1/walls/{wall}/screenshot", tool: "screenshot", tag: "Screenshots", summary: "Screenshot a wall",
                 detail: "Returns a PNG of one wall. A wall whose display is away still draws",
                 query: [Query(name: "scale", schema: .number("Pixels per point, 0.25 to 2. Default 1", min: 0.25, max: 2))], png: true, errors: [404, 409]),
        legacy(method: "GET", path: "/v1/tiles/{tile}/screenshot", tool: "screenshot", tag: "Screenshots", summary: "Screenshot a tile",
                 detail: "Returns a PNG of one tile",
                 query: [Query(name: "scale", schema: .number("Pixels per point, 0.25 to 2. Default 1", min: 0.25, max: 2))], png: true, errors: [404]),

        legacy(method: "GET", path: "/v1/credentials", tool: "list_credentials", tag: "Credentials", summary: "List credentials",
                 detail: "Returns the hosts with a credential and the names of their headers and cookies, never the values",
                 response: .ref("CredentialList")),
        legacy(method: "PUT", path: "/v1/credentials/{host}", tool: "set_credential", tag: "Credentials", summary: "Set a credential",
                 detail: "Saves headers and cookies that every tile on this host or its subdomains sends, like a Cloudflare Access service token. Wallboard keeps the values in the Keychain. Tiles on the host reload",
                 body: "SetCredential", response: .ref("Credential"), errors: [400],
                 example: #"{"headers": {"CF-Access-Client-Id": "<client id>", "CF-Access-Client-Secret": "<client secret>"}}"#),
        legacy(method: "DELETE", path: "/v1/credentials/{host}", tool: "remove_credential", tag: "Credentials", summary: "Remove a credential",
                 detail: "Removes the host's credential. Tiles on the host reload", response: .ref("RemovedCredential"), errors: [404]),
        legacy(method: "GET", path: "/v1/settings", tool: "get_settings", tag: "Settings", summary: "Get settings",
                 detail: "Returns every setting. Anyone with the token can read them", response: .ref("Settings")),
        legacy(method: "PATCH", path: "/v1/settings", tool: "update_settings", tag: "Settings", summary: "Change settings",
                 detail: "Changes the settings given. Needs Let MCP change settings in Wallboard Settings > API. The API switches, port, token and Accessibility stay with people",
                 body: "ChangeSettings", response: .ref("Settings"), errors: [400, 403, 409], example: #"{"default_expiry": 1800, "default_message_size": "large"}"#),
    ]

    static let description = APIDescription(
        title: "Wallboard API",
        version: "0.1",
        summary: """
        Wallboard turns one Mac display into a wall of web pages that agents drive. \
        Send the token from ~/Library/Application Support/Wallboard/token as a bearer token. \
        MCP clients connect to /mcp with the same token and get the same operations as tools; x-mcp-tool names each one.
        """,
        tokenPath: "~/Library/Application Support/Wallboard/token",
        bearerDescription: "The token in ~/Library/Application Support/Wallboard/token",
        license: License(name: "MIT", identifier: "MIT"),
        serverNote: "This Mac only",
        endpoints: endpoints,
        components: components,
        responseComponents: [
            ResponseComponent(code: 400, description: "The request is wrong"),
            ResponseComponent(code: 401, description: "Missing or wrong token"),
            ResponseComponent(code: 403, description: "Not allowed"),
            ResponseComponent(code: 404, description: "Not found"),
            ResponseComponent(code: 409, description: "Conflicts with the wall as it is"),
            ResponseComponent(code: 429, description: "Too many requests; Retry-After says when to try again"),
        ],
        commonResponses: [401, 429],
        pathExamples: pathExamples,
        jsonStyle: .foundation,
        copyRule: { legacyLines($0) }
    )

    static func intro(port: Int) -> String {
        let base = "http://127.0.0.1:\(port)"
        return #"""
        <p class="lede">Version 0.1 on <code>\#(base)</code>, this Mac only</p>
        <p>Send the token from <code>~/Library/Application Support/Wallboard/token</code> with every request:</p>
        <pre>curl -s -H "Authorization: Bearer $(cat ~/Library/Application\ Support/Wallboard/token)" \#(base)/v1/health</pre>
        <p>MCP clients connect to <code>\#(base)/mcp</code> with the same token and get the same operations as tools</p>
        <p>Wallboard refuses requests with an <code>Origin</code> header, so web pages can't call it</p>
        <p>This page and <a href="/openapi.json">openapi.json</a> need no token</p>
        """#
    }
}
