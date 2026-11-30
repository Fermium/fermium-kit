import FermiumAPI
import Foundation
import Testing

@Suite struct ContractTests {
    func routes(_ d: APIDescription) -> [(method: String, path: String)] {
        d.endpoints.map { (method: $0.verb.rawValue, path: $0.path) }
    }

    @Test func matchingRoutesAreClean() {
        #expect(APIContract.assertDocumented(routes: routes(WallboardSample.description), description: WallboardSample.description) == [])
        #expect(APIContract.assertDocumented(routes: routes(PeelGoodSample.description), description: PeelGoodSample.description) == [])
    }

    @Test func reportsRoutesWithoutDocs() {
        let d = WallboardSample.description
        let found = APIContract.assertDocumented(routes: routes(d) + [(method: "POST", path: "/v1/secret")], description: d)
        #expect(found == ["POST /v1/secret is a route but is missing from the description"])
    }

    @Test func reportsDocsWithoutRoutes() {
        let d = PeelGoodSample.description
        let found = APIContract.assertDocumented(routes: Array(routes(d).dropFirst()), description: d)
        #expect(found == ["GET /v1/health is described but has no route"])
    }

    @Test func reportsDuplicateIDsAndDanglingRefs() {
        var d = PeelGoodSample.description
        d.endpoints[1].operationID = d.endpoints[0].operationID
        d.endpoints[0].responses.append(Response(status: 200, description: "x", content: [Content(mediaType: "application/json", schema: .ref("Nope"))]))
        let found = APIContract.assertDocumented(routes: routes(d), description: d)
        #expect(found.contains("operation id health is used twice"))
        #expect(found.contains("health refers to Nope, which has no component"))
    }

    @Test func tagsKeepFirstSeenOrder() {
        #expect(WallboardSample.description.tags == ["Status", "Walls", "Tiles", "Grid", "Messages", "Screenshots", "Credentials", "Settings"])
        #expect(PeelGoodSample.description.tags == ["Status", "Printers", "Printing", "Docs"])
    }

    @Test func typeNamesCoverEverySchemaCase() {
        #expect(Schema.string(nullable: true).typeName == "string or null")
        #expect(Schema.string(format: "binary").typeName == "file")
        #expect(Schema.string(values: ["a", "b"]).typeName == "a | b")
        #expect(Schema.integer().typeName == "integer")
        #expect(Schema.number(nullable: true).typeName == "number or null")
        #expect(Schema.boolean().typeName == "boolean")
        #expect(Schema.array(.ref("Tile")).typeName == "array of Tile")
        #expect(Schema.object([]).typeName == "object")
        #expect(Schema.secondsOrTime().typeName == "number or string")
        #expect(Schema.secondsOrWord(word: "off").typeName == "number, off or null")
    }

    @Test func nullableAndWordSchemasDescribeThemselves() throws {
        let json = WallboardSample.description.openAPIDocument(port: 1).serialized(.foundation)
        #expect(json.contains("\"exclusiveMinimum\" : 0"))
        #expect(json.contains("\"enum\" : [\n                  \"never\"\n                ]"))
        #expect(json.contains("\"allOf\""))
    }

    @Test func parsesAndWritesJSON() throws {
        let text = #"{"b": [1, 2.5, true, null], "a": {"s": "q\"\né"}}"#
        let value = try #require(JSONValue(parsing: text))
        #expect(value.inline() == #"{"b": [1, 2.5, true, null], "a": {"s": "q\"\n\#u{e9}"}}"#)
        #expect(value["a"]?["s"]?.stringValue == "q\"\n\u{e9}")
        #expect(value.serialized(.foundation).hasPrefix("{\n  \"a\" : {"))
        #expect(JSONValue(parsing: "{") == nil)
        #expect(JSONValue(parsing: "[1] x") == nil)
        #expect(JSONValue.array([]).serialized(.foundation) == "[\n\n]")
        #expect(JSONValue.object([]).serialized() == "{}")
    }

    @Test func themesDifferOnlyInTheirTokens() {
        let d = PeelGoodSample.description
        var theme = DocsTheme.paper
        theme.accent = "#123456"
        theme.verbs.get = "#010101"
        let html = d.docsHTML(port: 1, theme: theme, intro: "")
        #expect(html.contains("a { color: #123456; text-decoration: none; }"))
        #expect(html.contains(".get { background: #010101; }"))
    }
}
