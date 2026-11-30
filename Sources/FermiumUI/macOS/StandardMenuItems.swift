#if os(macOS)
import AppKit
import FermiumCore

@MainActor
private final class ActionItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(title: String, key: String = "", handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { handler() }
}

@MainActor
public enum StandardMenuItems {
    public static func tail(updates: UpdateControls?, settings: @escaping @MainActor () -> Void, about: @escaping @MainActor () -> Void,
                            name: String = ProcessInfo.processInfo.processName) -> [NSMenuItem] {
        var items: [NSMenuItem] = [
            ActionItem(title: "Settings\u{2026}", key: ",", handler: settings),
            ActionItem(title: "About \(name)", handler: about),
        ]
        if let updates {
            items.append(ActionItem(title: "Check for Updates\u{2026}") { updates.checkForUpdates() })
        }
        items.append(NSMenuItem(title: "Quit \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return items
    }
}
#endif
