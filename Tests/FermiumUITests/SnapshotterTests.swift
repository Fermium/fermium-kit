#if os(macOS)
import AppKit
import FermiumCore
import SwiftUI
import Testing
@testable import FermiumUI

@MainActor
@Suite(.serialized) struct SnapshotterTests {
    func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("snap-\(UUID().uuidString)", isDirectory: true)
    }

    func window<V: View>(_ view: V, size: CGSize) -> NSWindow {
        let w = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.contentViewController = NSHostingController(rootView: view)
        w.setContentSize(size)
        return w
    }

    @Test func absentFlagReturnsFalse() {
        #expect(Snapshotter.run(args: ["app"], surfaces: []) == false)
    }

    @Test func rendersBothAppearances() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let surface = Snapshotter.Surface(name: "plain") {
            self.window(VStack { Text("Hello"); Color.primary.frame(height: 40) }.padding().frame(width: 240, height: 160), size: CGSize(width: 240, height: 160))
        }
        #expect(Snapshotter.run(args: ["app", "--snapshots", dir.path], surfaces: [surface]))
        let light = try Data(contentsOf: dir.appendingPathComponent("plain-light.png"))
        let dark = try Data(contentsOf: dir.appendingPathComponent("plain-dark.png"))
        #expect(!light.isEmpty)
        #expect(!dark.isEmpty)
        #expect(light != dark)
    }

    @Test func aboutViewSnapshots() throws {
        let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/about-snapshots", isDirectory: true)
        let identity = AppIdentity(bundleID: "ltd.fermium.test", name: "Test App", folderName: "Test", version: "1.2", build: "34")
        let licence = Licence(text: "MIT", thirdParty: [.init(name: "Sparkle", version: "2.10.1", licence: "MIT", text: "Sparkle text")])
        let size = CGSize(width: 360, height: 460)
        let surface = Snapshotter.Surface(name: "about", make: {
            let view = AboutView(identity: identity, icon: Image(systemName: "app.fill"), updates: FakeUpdates(), licence: licence,
                                 credits: [Credit(name: "Someone", url: URL(string: "https://example.com"), role: "Icon")])
                .frame(width: size.width, height: size.height)
            return self.window(view, size: size)
        }, backdrop: .mockDesktop(wallpaper: nil))
        #expect(Snapshotter.run(args: ["--snapshots", dir.path], surfaces: [surface]))
        for suffix in ["light", "dark"] {
            let url = dir.appendingPathComponent("about-\(suffix).png")
            print(url.path)
            #expect((try Data(contentsOf: url)).count > 0)
        }
    }
}
#endif
