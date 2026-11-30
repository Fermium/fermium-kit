#if os(macOS)
import AppKit
import Testing
@testable import FermiumUI

@MainActor
@Suite struct AppWindowsTests {
    final class Recorder {
        var accessory = true
        var presented = 0
        var changes: [Bool] = []
    }

    func registry(_ r: Recorder) -> AppWindows {
        AppWindows(hooks: .init(
            isAccessory: { r.accessory },
            setAccessory: { r.accessory = $0; r.changes.append($0) },
            present: { _ in r.presented += 1 }
        ))
    }

    @Test func reusesOneWindowPerID() {
        let r = Recorder()
        let windows = registry(r)
        var made = 0
        let a = windows.show(id: "a") { made += 1; return NSWindow() }
        let b = windows.show(id: "a") { made += 1; return NSWindow() }
        #expect(a === b)
        #expect(made == 1)
        #expect(r.presented == 2)
        #expect(windows.openIDs == ["a"])
    }

    @Test func returnsToAccessoryWhenLastWindowCloses() {
        let r = Recorder()
        let windows = registry(r)
        windows.show(id: "a") { NSWindow() }
        windows.show(id: "b") { NSWindow() }
        #expect(r.accessory == false)
        windows.closed(id: "a")
        #expect(r.accessory == false)
        windows.closed(id: "b")
        #expect(r.accessory == true)
        #expect(r.changes == [false, true])
        #expect(windows.openIDs.isEmpty)
    }

    @Test func leavesARegularAppAlone() {
        let r = Recorder()
        r.accessory = false
        let windows = registry(r)
        windows.show(id: "a") { NSWindow() }
        windows.closed(id: "a")
        #expect(r.changes.isEmpty)
    }

    @Test func menuTailHasTheStandardItems() {
        let items = StandardMenuItems.tail(updates: nil, settings: {}, about: {}, name: "Test")
        #expect(items.map(\.title) == ["Settings\u{2026}", "About Test", "Quit Test"])
    }
}
#endif
