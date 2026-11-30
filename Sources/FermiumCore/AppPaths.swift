import Foundation

public struct AppPaths: Sendable {
    public let identity: AppIdentity
    public let envPrefix: String
    private let environment: [String: String]
    private let libraryRoot: URL?

    public init(identity: AppIdentity, envPrefix: String, environment: [String: String]? = nil, libraryRoot: URL? = nil) {
        self.identity = identity
        self.envPrefix = envPrefix
        self.environment = environment ?? ProcessInfo.processInfo.environment
        self.libraryRoot = libraryRoot
    }

    public var supportEnvironmentKey: String { envPrefix + "_SUPPORT_DIR" }

    public var support: URL {
        if let dir = environment[supportEnvironmentKey], !dir.isEmpty {
            return URL(fileURLWithPath: (dir as NSString).expandingTildeInPath, isDirectory: true)
        }
        return library("Application Support")
    }

    public var logs: URL { library("Logs") }
    public var token: URL { support.appendingPathComponent("token") }
    public var logFileName: String { identity.folderName + ".log" }
    public var logFile: URL { logs.appendingPathComponent(logFileName) }

    private func library(_ sub: String) -> URL {
        let root = libraryRoot ?? FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        return root.appendingPathComponent(sub, isDirectory: true).appendingPathComponent(identity.folderName, isDirectory: true)
    }
}
