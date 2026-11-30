#if os(macOS)
import AppKit

@MainActor
public enum Snapshotter {
    public enum Method: Sendable {
        case offscreen
        case screenCapture
    }

    public enum Backdrop {
        case none
        case mockDesktop(wallpaper: NSImage?)
    }

    public struct Surface {
        public var name: String
        public var make: @MainActor () -> NSWindow
        public var backdrop: Backdrop
        public var method: Method

        public init(name: String, make: @escaping @MainActor () -> NSWindow, backdrop: Backdrop = .none, method: Method = .offscreen) {
            self.name = name
            self.make = make
            self.backdrop = backdrop
            self.method = method
        }
    }

    private static let scale: CGFloat = 2

    public static func run(args: [String], surfaces: [Surface]) -> Bool {
        guard let index = args.firstIndex(of: "--snapshots") else { return false }
        let path = index + 1 < args.count ? args[index + 1] : "snapshots"
        let dir = URL(fileURLWithPath: path, isDirectory: true)
        _ = NSApplication.shared
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            fail("cannot create \(dir.path): \(error.localizedDescription)")
        }
        if surfaces.contains(where: { $0.method == .screenCapture }) && !CGPreflightScreenCaptureAccess() {
            fail("screen capture surfaces need Screen Recording access for this process; grant it to the terminal and run again")
        }
        for surface in surfaces {
            for (suffix, name) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
                let appearance = NSAppearance(named: name)!
                let url = dir.appendingPathComponent("\(surface.name)-\(suffix).png")
                let rep: NSBitmapImageRep?
                switch surface.method {
                case .offscreen: rep = offscreen(surface, appearance: appearance)
                case .screenCapture: rep = screenCapture(surface, appearance: appearance, to: url)
                }
                if surface.method == .offscreen { save(rep, url) }
            }
        }
        print("snapshots in \(dir.path)")
        return true
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("snapshots: \(message)\n".utf8))
        exit(1)
    }

    private final class ShotWindow: NSWindow {
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
        @objc func _hasActiveAppearance() -> Bool { true }
        @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
        @objc func _hasKeyAppearance() -> Bool { true }
        @objc func _hasActiveControls() -> Bool { true }
        @objc func hasKeyAppearance() -> Bool { true }
    }

    private static func prepare(_ w: NSWindow, appearance: NSAppearance) -> AnyClass? {
        var original: AnyClass?
        if type(of: w) == NSWindow.self {
            original = object_setClass(w, ShotWindow.self)
        }
        w.appearance = appearance
        w.isReleasedWhenClosed = false
        w.animationBehavior = .none
        if w.styleMask.contains(.borderless) {
            w.isOpaque = false
            w.backgroundColor = .clear
            if let view = w.contentView, view.frame.size == .zero { w.setContentSize(view.fittingSize) }
        }
        return original
    }

    private static func restore(_ w: NSWindow, _ original: AnyClass?) {
        w.orderOut(nil)
        if let original { object_setClass(w, original) }
    }

    private static func park(_ w: NSWindow) {
        w.setFrameTopLeftPoint(NSPoint(x: -20_000, y: -10_000))
    }

    private static func settle(_ seconds: Double, _ w: NSWindow, parked: Bool) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
        if parked { park(w) }
        w.contentView?.layoutSubtreeIfNeeded()
        w.displayIfNeeded()
    }

    private static func offscreen(_ surface: Surface, appearance: NSAppearance) -> NSBitmapImageRep? {
        let w = surface.make()
        let original: AnyClass? = prepare(w, appearance: appearance)
        park(w)
        w.orderFrontRegardless()
        settle(0.4, w, parked: true)
        defer { restore(w, original) }
        guard let shot = windowImage(w) else { return nil }
        if case .mockDesktop(let wallpaper) = surface.backdrop {
            return onDesktop(shot, wallpaper: wallpaper, appearance: appearance)
        }
        return shot
    }

    private static func draw(_ view: NSView) -> NSBitmapImageRep? {
        let bounds = view.bounds
        guard let rep = bitmap(width: bounds.width, height: bounds.height) else { return nil }
        rep.size = bounds.size
        view.cacheDisplay(in: bounds, to: rep)
        return rep
    }

    private static func bitmap(width: CGFloat, height: CGFloat) -> NSBitmapImageRep? {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    }

    private static func windowImage(_ w: NSWindow) -> NSBitmapImageRep? {
        guard let frameView = w.contentView?.superview, let content = draw(frameView) else { return nil }
        let size = frameView.bounds.size
        let radius: CGFloat = w.toolbar == nil ? 16 : 26
        let dark = w.appearance?.name == .darkAqua
        return composite(size: size, appearance: w.appearance!, pad: 50) { rect in
            let shape = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(dark ? 0.6 : 0.35)
            shadow.shadowBlurRadius = 30
            shadow.shadowOffset = NSSize(width: 0, height: -12)
            shadow.set()
            NSColor.windowBackgroundColor.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            content.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            (dark ? NSColor.white.withAlphaComponent(0.18) : NSColor.black.withAlphaComponent(0.12)).setStroke()
            shape.lineWidth = 1 / scale
            shape.stroke()
        }
    }

    private static func composite(size: NSSize, appearance: NSAppearance, pad: CGFloat, _ body: (NSRect) -> Void) -> NSBitmapImageRep? {
        let canvas = NSSize(width: size.width + 2 * pad, height: size.height + 2 * pad)
        guard let rep = bitmap(width: canvas.width, height: canvas.height),
              let ctx = { rep.size = canvas; return NSGraphicsContext(bitmapImageRep: rep) }() else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        appearance.performAsCurrentDrawingAppearance {
            body(NSRect(x: pad, y: pad, width: size.width, height: size.height))
        }
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func flatWallpaper(dark: Bool) -> NSColor {
        NSColor(white: dark ? 0.16 : 0.84, alpha: 1)
    }

    private static func onDesktop(_ shot: NSBitmapImageRep, wallpaper: NSImage?, appearance: NSAppearance) -> NSBitmapImageRep? {
        let margin: CGFloat = 56
        let size = NSSize(width: shot.size.width + 2 * margin, height: shot.size.height + 2 * margin)
        guard let rep = bitmap(width: size.width, height: size.height),
              let ctx = { rep.size = size; return NSGraphicsContext(bitmapImageRep: rep) }() else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        let rect = NSRect(origin: .zero, size: size)
        if let wallpaper {
            wallpaper.draw(in: fill(wallpaper.size, into: rect), from: .zero, operation: .copy, fraction: 1)
        } else {
            flatWallpaper(dark: appearance.name == .darkAqua).setFill()
            rect.fill()
        }
        shot.draw(in: NSRect(x: margin, y: margin, width: shot.size.width, height: shot.size.height),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func fill(_ image: NSSize, into rect: NSRect) -> NSRect {
        guard image.width > 0, image.height > 0 else { return rect }
        let factor = max(rect.width / image.width, rect.height / image.height)
        let size = NSSize(width: image.width * factor, height: image.height * factor)
        return NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
    }

    private final class DesktopView: NSView {
        let wallpaper: NSImage?
        let flat: NSColor
        init(frame: NSRect, wallpaper: NSImage?, flat: NSColor) {
            self.wallpaper = wallpaper
            self.flat = flat
            super.init(frame: frame)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func draw(_ dirtyRect: NSRect) {
            if let wallpaper {
                wallpaper.draw(in: Snapshotter.fill(wallpaper.size, into: bounds), from: .zero, operation: .copy, fraction: 1)
            } else {
                flat.setFill()
                bounds.fill()
            }
        }
    }

    private static func screenCapture(_ surface: Surface, appearance: NSAppearance, to url: URL) -> NSBitmapImageRep? {
        let dark = appearance.name == .darkAqua
        var desktop: NSWindow?
        if case .mockDesktop(let wallpaper) = surface.backdrop, let screen = NSScreen.main {
            let d = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            d.isReleasedWhenClosed = false
            d.level = .floating
            d.appearance = appearance
            d.contentView = DesktopView(frame: NSRect(origin: .zero, size: screen.frame.size), wallpaper: wallpaper, flat: flatWallpaper(dark: dark))
            d.setFrame(screen.frame, display: true)
            d.orderFrontRegardless()
            desktop = d
        }
        let w = surface.make()
        let original: AnyClass? = prepare(w, appearance: appearance)
        if desktop != nil, let screen = NSScreen.main {
            w.level = .floating
            let f = w.frame
            w.setFrameOrigin(NSPoint(x: screen.frame.midX - f.width / 2, y: screen.frame.midY - f.height / 2))
        }
        NSRunningApplication.current.activate(from: NSWorkspace.shared.frontmostApplication ?? .current, options: [])
        NSApp.activate(ignoringOtherApps: true)
        w.orderFrontRegardless()
        settle(1.0, w, parked: false)
        let ok: Bool
        if desktop != nil {
            let pad: CGFloat = 56
            let r = w.frame.insetBy(dx: -pad, dy: -pad)
            let top = (NSScreen.screens.first?.frame.height ?? 0) - r.maxY
            ok = capture(["-R", "\(Int(r.minX)),\(Int(top)),\(Int(r.width)),\(Int(r.height))"], to: url)
        } else {
            ok = capture(["-o", "-l", String(w.windowNumber)], to: url)
        }
        restore(w, original)
        desktop?.orderOut(nil)
        if !ok { fail("screencapture failed for \(url.lastPathComponent)") }
        print("wrote \(url.lastPathComponent)")
        return nil
    }

    private static func capture(_ args: [String], to url: URL) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x"] + args + [url.path]
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0 && FileManager.default.fileExists(atPath: url.path)
    }

    private static func save(_ rep: NSBitmapImageRep?, _ url: URL) {
        guard let rep, let data = rep.representation(using: .png, properties: [:]) else { fail("could not render \(url.lastPathComponent)") }
        do { try data.write(to: url) } catch { fail("could not write \(url.path)") }
        print("wrote \(url.lastPathComponent) \(rep.pixelsWide)x\(rep.pixelsHigh)")
    }
}
#endif
