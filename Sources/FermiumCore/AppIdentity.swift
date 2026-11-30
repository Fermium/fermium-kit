import Foundation

public struct AppIdentity: Sendable, Hashable {
    public let bundleID: String
    public let name: String
    public let folderName: String
    public let version: String
    public let build: String

    public init(bundleID: String, name: String, folderName: String, version: String, build: String) {
        self.bundleID = bundleID
        self.name = name
        self.folderName = folderName
        self.version = version
        self.build = build
    }

    public static func current(folder: String? = nil, bundle: Bundle = .main) -> AppIdentity {
        let info = bundle.infoDictionary ?? [:]
        let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? ProcessInfo.processInfo.processName
        return AppIdentity(
            bundleID: bundle.bundleIdentifier ?? name,
            name: name,
            folderName: folder ?? name,
            version: (info["CFBundleShortVersionString"] as? String) ?? "0",
            build: (info["CFBundleVersion"] as? String) ?? "0"
        )
    }
}
