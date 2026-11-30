#if os(macOS)
import Carbon.HIToolbox
import Foundation

public struct Shortcut: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var isAllowed: Bool {
        modifiers & UInt32(controlKey | optionKey | cmdKey) != 0 || Shortcut.functionKeys.keys.contains(keyCode)
    }

    public var modifierSymbols: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "\u{2303}" }
        if modifiers & UInt32(optionKey) != 0 { s += "\u{2325}" }
        if modifiers & UInt32(shiftKey) != 0 { s += "\u{21E7}" }
        if modifiers & UInt32(cmdKey) != 0 { s += "\u{2318}" }
        return s
    }

    public var displayString: String { display(keyName: Shortcut.layoutName) }

    public func display(keyName: (UInt32) -> String?) -> String {
        modifierSymbols + keyLabel(keyName)
    }

    public func keys(keyName: (UInt32) -> String?) -> [String] {
        modifierSymbols.map(String.init) + [keyLabel(keyName)]
    }

    private func keyLabel(_ keyName: (UInt32) -> String?) -> String {
        Shortcut.specialKeys[keyCode] ?? Shortcut.functionKeys[keyCode] ?? keyName(keyCode)?.uppercased() ?? "?"
    }

    public static func layoutName(_ keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return nil }
        var dead: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status = bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate($0, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }

    static let specialKeys: [UInt32: String] = [
        UInt32(kVK_Space): "Space", UInt32(kVK_Return): "\u{21A9}", UInt32(kVK_Tab): "\u{21E5}", UInt32(kVK_Delete): "\u{232B}",
        UInt32(kVK_ForwardDelete): "\u{2326}", UInt32(kVK_Escape): "\u{238B}", UInt32(kVK_LeftArrow): "\u{2190}",
        UInt32(kVK_RightArrow): "\u{2192}", UInt32(kVK_UpArrow): "\u{2191}", UInt32(kVK_DownArrow): "\u{2193}",
        UInt32(kVK_Home): "\u{2196}", UInt32(kVK_End): "\u{2198}", UInt32(kVK_PageUp): "\u{21DE}", UInt32(kVK_PageDown): "\u{21DF}",
    ]

    static let functionKeys: [UInt32: String] = [
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3", UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5",
        UInt32(kVK_F6): "F6", UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9", UInt32(kVK_F10): "F10",
        UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12", UInt32(kVK_F13): "F13", UInt32(kVK_F14): "F14", UInt32(kVK_F15): "F15",
        UInt32(kVK_F16): "F16", UInt32(kVK_F17): "F17", UInt32(kVK_F18): "F18", UInt32(kVK_F19): "F19",
    ]
}
#endif
