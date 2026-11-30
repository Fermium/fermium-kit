#if os(macOS)
import AppKit
import ImageIO
import UniformTypeIdentifiers

public enum IconWriter {
    public struct Failure: Error, CustomStringConvertible {
        public let description: String
    }

    public static let smallLimit = 64

    public static func icns(draw: (Int) -> CGImage, smallDraw: ((Int) -> CGImage)? = nil, to url: URL) throws {
        let fm = FileManager.default
        let set = fm.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
        try fm.createDirectory(at: set, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: set) }

        func image(_ px: Int) -> CGImage {
            if px < smallLimit, let smallDraw { return smallDraw(px) }
            return draw(px)
        }

        for base in [16, 32, 128, 256, 512] {
            try png(image(base), to: set.appendingPathComponent("icon_\(base)x\(base).png"))
            try png(image(base * 2), to: set.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
        }

        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        process.arguments = ["-c", "icns", set.path, "-o", url.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(description: "iconutil failed") }
    }

    public static func png(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw Failure(description: "cannot write \(url.lastPathComponent)")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure(description: "cannot write \(url.lastPathComponent)") }
    }
}
#endif
