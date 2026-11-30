#if os(macOS)
import AppKit

@MainActor
public final class AppWindows {
    public struct Hooks: Sendable {
        public var isAccessory: @MainActor () -> Bool
        public var setAccessory: @MainActor (Bool) -> Void
        public var present: @MainActor (NSWindow) -> Void

        public init(isAccessory: @escaping @MainActor () -> Bool,
                    setAccessory: @escaping @MainActor (Bool) -> Void,
                    present: @escaping @MainActor (NSWindow) -> Void) {
            self.isAccessory = isAccessory
            self.setAccessory = setAccessory
            self.present = present
        }

        public static let system = Hooks(
            isAccessory: { NSApp.activationPolicy() == .accessory },
            setAccessory: { accessory in
                _ = NSApp.setActivationPolicy(accessory ? .accessory : .regular)
            },
            present: { window in
                DispatchQueue.main.async {
                    NSApp.activate()
                    window.makeKeyAndOrderFront(nil)
                    window.orderFrontRegardless()
                }
            }
        )
    }

    public static let shared = AppWindows()

    private let hooks: Hooks
    private var windows: [String: NSWindow] = [:]
    private var observers: [String: NSObjectProtocol] = [:]
    private var promoted = false

    public init(hooks: Hooks = .system) {
        self.hooks = hooks
    }

    public var openIDs: Set<String> { Set(windows.keys) }

    public func window(id: String) -> NSWindow? { windows[id] }

    @discardableResult
    public func show(id: String, make: () -> NSWindow) -> NSWindow {
        let window: NSWindow
        if let existing = windows[id] {
            window = existing
        } else {
            window = make()
            window.isReleasedWhenClosed = false
            windows[id] = window
            observers[id] = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.closed(id: id) }
            }
        }
        if !promoted, hooks.isAccessory() {
            promoted = true
            hooks.setAccessory(false)
        }
        hooks.present(window)
        return window
    }

    public func closed(id: String) {
        guard windows.removeValue(forKey: id) != nil else { return }
        if let token = observers.removeValue(forKey: id) { NotificationCenter.default.removeObserver(token) }
        if windows.isEmpty, promoted {
            promoted = false
            hooks.setAccessory(true)
        }
    }
}
#endif
