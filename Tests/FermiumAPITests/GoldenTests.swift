import FermiumAPI
import Foundation
import Testing

func fixture(_ name: String) throws -> String {
    let parts = name.split(separator: ".", maxSplits: 1).map(String.init)
    let url = try #require(Bundle.module.url(forResource: parts[0], withExtension: parts[1], subdirectory: "Fixtures"))
    return try String(contentsOf: url, encoding: .utf8)
}

func firstDifference(_ got: String, _ want: String) -> String? {
    if got == want { return nil }
    let a = got.components(separatedBy: "\n")
    let b = want.components(separatedBy: "\n")
    for i in 0..<max(a.count, b.count) {
        let x = i < a.count ? a[i] : "(end)"
        let y = i < b.count ? b[i] : "(end)"
        if x != y { return "line \(i + 1)\ngot:  \(x.prefix(400))\nwant: \(y.prefix(400))" }
    }
    return "differs"
}

@Suite struct GoldenTests {
    @Test func wallboardOpenAPIMatchesTheApp() throws {
        let got = String(decoding: WallboardSample.description.openAPIJSON(port: 47320), as: UTF8.self)
        let diff = firstDifference(got, try fixture("wallboard-openapi.json"))
        #expect(diff == nil, "\(diff ?? "")")
    }

    @Test func wallboardDocsMatchTheApp() throws {
        let got = WallboardSample.description.docsHTML(port: 47320, theme: .graphite, intro: WallboardSample.intro(port: 47320))
        let diff = firstDifference(got, try fixture("wallboard-docs.html"))
        #expect(diff == nil, "\(diff ?? "")")
    }

    @Test func peelGoodOpenAPIMatchesTheApp() throws {
        let got = String(decoding: PeelGoodSample.description.openAPIJSON(port: 47311), as: UTF8.self)
        let diff = firstDifference(got, try fixture("peelgood-openapi.json"))
        #expect(diff == nil, "\(diff ?? "")")
    }

    @Test func peelGoodDocsMatchTheApp() throws {
        let got = PeelGoodSample.description.docsHTML(port: 47311, theme: .paper, intro: PeelGoodSample.intro(port: 47311))
        let diff = firstDifference(got, try fixture("peelgood-docs.html"))
        #expect(diff == nil, "\(diff ?? "")")
    }
}
