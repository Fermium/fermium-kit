#if os(macOS)
import AppKit
import SwiftUI

public struct SettingsPane {
    public let title: String
    public let symbol: String
    let view: AnyView

    public init<Content: View>(title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.view = AnyView(content())
    }
}

@MainActor
public final class SettingsWindow {
    public static let windowID = "settings"

    private let panes: [SettingsPane]
    private let windows: AppWindows
    private let windowTitle: String?

    public init(panes: [SettingsPane], title: String? = nil, windows: AppWindows = .shared) {
        self.panes = panes
        self.windowTitle = title
        self.windows = windows
    }

    public var window: NSWindow? { windows.window(id: Self.windowID) }

    public func show(pane title: String? = nil) {
        let window = windows.show(id: Self.windowID) { makeWindow() }
        if let title, let tabs = window.contentViewController as? NSTabViewController,
           let index = tabs.tabViewItems.firstIndex(where: { $0.label == title }) {
            tabs.selectedTabViewItemIndex = index
        }
    }

    private func makeWindow() -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        for pane in panes {
            let host = NSHostingController(rootView: pane.view)
            host.sizingOptions = .preferredContentSize
            host.title = windowTitle ?? pane.title
            let item = NSTabViewItem(viewController: host)
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.center()
        return window
    }
}
#endif
