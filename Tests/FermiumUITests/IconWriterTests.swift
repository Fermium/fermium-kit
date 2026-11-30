#if os(macOS)
import AppKit
import Testing
@testable import FermiumUI

@Suite struct IconWriterTests {
    func image(_ px: Int, white: CGFloat) -> CGImage {
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(gray: white, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: px, height: px))
        return ctx.makeImage()!
    }

    @Test func writesIcns() throws {
        #expect(FileManager.default.isExecutableFile(atPath: "/usr/bin/iconutil"))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("icon-\(UUID().uuidString).icns")
        defer { try? FileManager.default.removeItem(at: url) }
        try IconWriter.icns(draw: { image($0, white: 0.2) }, smallDraw: nil, to: url)
        let data = try Data(contentsOf: url)
        #expect(data.prefix(4) == Data("icns".utf8))
    }

    @Test func smallDrawUsedBelowLimit() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("icon-\(UUID().uuidString).icns")
        defer { try? FileManager.default.removeItem(at: url) }
        nonisolated(unsafe) var small: [Int] = []
        nonisolated(unsafe) var full: [Int] = []
        try IconWriter.icns(draw: { full.append($0); return image($0, white: 0.2) },
                            smallDraw: { small.append($0); return image($0, white: 0.8) }, to: url)
        #expect(Set(small) == [16, 32])
        #expect(full.allSatisfy { $0 >= 64 })
        #expect(!full.isEmpty)
    }
}
#endif
