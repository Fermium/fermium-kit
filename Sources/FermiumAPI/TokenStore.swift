#if os(macOS)
import FermiumCore
import Foundation
import Security

public final class TokenStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public convenience init(paths: AppPaths) {
        self.init(url: paths.token)
    }

    public func load() -> String {
        if let data = try? Data(contentsOf: url),
           let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           token.count >= 32 {
            restrictPermissions(url)
            return token
        }
        return rotate()
    }

    @discardableResult
    public func rotate() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        writePrivate(Data((token + "\n").utf8))
        AppLog.info("api", "new API token saved to \(url.path)")
        return token
    }

    public static func constantTimeEqual(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count, !y.isEmpty else { return false }
        return zip(x, y).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private func writePrivate(_ data: Data) {
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temp = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            AppLog.error("api", "can't write \(url.path)")
            return
        }
        restrictPermissions(temp)
        if rename(temp.path, url.path) != 0 {
            AppLog.error("api", "can't save \(url.path): \(String(cString: strerror(errno)))")
            try? FileManager.default.removeItem(at: temp)
        }
    }

    private func restrictPermissions(_ url: URL) {
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
#endif
