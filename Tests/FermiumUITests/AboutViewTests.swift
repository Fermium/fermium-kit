import FermiumCore
import SwiftUI
import Testing
@testable import FermiumUI

@MainActor
final class FakeUpdates: UpdateControls {
    var checksAutomatically = true
    var installsAutomatically = false
    var checks = 0
    func checkForUpdates() { checks += 1 }
}

@MainActor
@Suite struct AboutViewTests {
    let identity = AppIdentity(bundleID: "ltd.fermium.test", name: "Test", folderName: "Test", version: "1.2", build: "34")
    let licence = Licence(text: "MIT", thirdParty: [.init(name: "Sparkle", version: "2.10.1", licence: "MIT", text: "Sparkle text")])

    func view(updates: UpdateControls?) -> AboutView<EmptyView> {
        AboutView(identity: identity, icon: Image(systemName: "app"), updates: updates, licence: licence,
                  credits: [Credit(name: "Someone", url: URL(string: "https://example.com"), role: "Icon")])
    }

    @Test(arguments: [ColorScheme.light, ColorScheme.dark])
    func rendersInBothAppearances(scheme: ColorScheme) {
        let renderer = ImageRenderer(content: view(updates: FakeUpdates()).environment(\.colorScheme, scheme))
        #expect(renderer.cgImage != nil)
    }

    @Test func updateRowsAbsentWithoutUpdates() {
        #expect(view(updates: nil).showsUpdateRows == false)
        #expect(view(updates: FakeUpdates()).showsUpdateRows == true)
        let renderer = ImageRenderer(content: view(updates: nil))
        #expect(renderer.cgImage != nil)
    }

    @Test func versionLine() {
        #expect(view(updates: nil).versionText == "Version 1.2 (34)")
    }

    @Test func bundledLicenceFallsBack() {
        #expect(Licence.bundled(resource: "missing-file").text == Licence.fallbackText)
    }
}
