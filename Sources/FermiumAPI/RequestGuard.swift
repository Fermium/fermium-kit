#if os(macOS)
import FermiumCore
import Foundation

public struct RequestGuard: Sendable {
    public enum OriginPolicy: Sendable {
        case refuseAny
        case allowLoopback
    }

    public var identity: AppIdentity

    public init(identity: AppIdentity) {
        self.identity = identity
    }

    public static func isLoopback(_ ip: String?) -> Bool {
        guard let ip else { return false }
        return ip.hasPrefix("127.") || ip == "::1" || ip.hasPrefix("::ffff:127.")
    }

    public static func isLocalOrigin(_ origin: String) -> Bool {
        guard let url = URL(string: origin), let host = url.host()?.lowercased() else { return false }
        return host == "127.0.0.1" || host == "localhost" || host == "[::1]" || host == "::1"
    }

    public func checkPeer(_ ip: String?) -> APIReply? {
        Self.isLoopback(ip) ? nil : .error(code: "not_local", message: wire("Only this Mac can connect"), status: 403)
    }

    public func checkHost(_ authority: String?, port: Int) -> APIReply? {
        let host = authority?.lowercased() ?? ""
        guard host == "127.0.0.1:\(port)" || host == "localhost:\(port)" else {
            return .error(code: "bad_host", message: wire("Host must be 127.0.0.1:\(port)"), status: 403)
        }
        return nil
    }

    public func checkOrigin(_ origin: String?, policy: OriginPolicy, method: String, path: String) -> APIReply? {
        guard let origin else { return nil }
        switch policy {
        case .refuseAny:
            AppLog.warning("api", "refused \(method) \(path): request has an Origin header")
        case .allowLoopback:
            if Self.isLocalOrigin(origin) { return nil }
            AppLog.warning("api", "refused \(method) \(path) from origin \(origin)")
        }
        return .error(code: "origin_not_allowed", message: wire("Requests from web pages aren't allowed"), status: 403)
    }

    public func checkBearer(_ header: String?, token: String, method: String, path: String) -> APIReply? {
        let header = header ?? ""
        let reason: String
        if header.isEmpty {
            reason = "missing token"
        } else if header.count > 7, header.prefix(7).lowercased() == "bearer ",
                  TokenStore.constantTimeEqual(String(header.dropFirst(7)).trimmingCharacters(in: .whitespaces), token) {
            return nil
        } else {
            reason = "wrong token"
        }
        AppLog.warning("api", "auth failed for \(method) \(path): \(reason)")
        return .error(code: "unauthorized",
                      message: wire("Send the token from ~/Library/Application Support/\(identity.folderName)/token as a bearer token"),
                      status: 401,
                      headers: [("WWW-Authenticate", "Bearer realm=\"\(identity.name)\"")])
    }
}
#endif
