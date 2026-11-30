#if os(macOS)
import FermiumCore
import Testing

@MainActor
@Suite struct LoginItemTests {
    @Test func notLiveTracksTheRequestedState() {
        let item = LoginItem(live: false)
        #expect(!item.isOn)
        #expect(!item.needsApproval)
        item.set(true)
        #expect(item.isOn)
        item.set(false)
        #expect(!item.isOn)
        #expect(item.lastError == nil)
    }
}

@Suite struct ShortcutTests {
    @Test func displayStringUsesAppleOrder() {
        let shortcut = Shortcut(keyCode: 49, modifiers: 0x1000 | 0x0800 | 0x0200 | 0x0100)
        #expect(shortcut.displayString == "\u{2303}\u{2325}\u{21E7}\u{2318}Space")
        #expect(shortcut.isAllowed)
    }
}
#endif
