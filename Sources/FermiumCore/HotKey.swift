#if os(macOS)
import Carbon.HIToolbox
import Foundation

@MainActor
public final class HotKey {
    private var ref: EventHotKeyRef?
    private let id: UInt32
    private static var nextID: UInt32 = 1
    private static var actions: [UInt32: @MainActor () -> Void] = [:]
    private static var handler: EventHandlerRef?
    private static let signature = OSType(0x4652_4D4B)

    public init?(_ shortcut: Shortcut, action: @escaping @MainActor () -> Void) {
        guard HotKey.installHandler() else { return nil }
        id = HotKey.nextID
        HotKey.nextID += 1
        let hotKeyID = EventHotKeyID(signature: HotKey.signature, id: id)
        var registered: EventHotKeyRef?
        guard RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &registered) == noErr else {
            return nil
        }
        ref = registered
        HotKey.actions[id] = action
    }

    public func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        HotKey.actions[id] = nil
    }

    private static func installHandler() -> Bool {
        if handler != nil { return true }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var pressed = EventHotKeyID()
            let got = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                        MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            guard got == noErr, pressed.signature == HotKey.signature else { return OSStatus(eventNotHandledErr) }
            let id = pressed.id
            Task { @MainActor in HotKey.actions[id]?() }
            return noErr
        }, 1, &spec, nil, &handler)
        return status == noErr
    }
}
#endif
