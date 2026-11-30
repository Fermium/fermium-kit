import FermiumCore
import Foundation
import Testing

@Suite struct AppPathsTests {
    let identity = AppIdentity(bundleID: "com.fermium.demo", name: "Demo App", folderName: "Demo App", version: "1.0", build: "7")

    @Test func environmentOverridesSupport() {
        let paths = AppPaths(identity: identity, envPrefix: "DEMO", environment: ["DEMO_SUPPORT_DIR": "/tmp/demo-support"])
        #expect(paths.support.path == "/tmp/demo-support")
        #expect(paths.token.path == "/tmp/demo-support/token")
        #expect(paths.supportEnvironmentKey == "DEMO_SUPPORT_DIR")
    }

    @Test func defaultsToLibraryFolders() {
        let root = URL(fileURLWithPath: "/tmp/lib", isDirectory: true)
        let paths = AppPaths(identity: identity, envPrefix: "DEMO", environment: [:], libraryRoot: root)
        #expect(paths.support.path == "/tmp/lib/Application Support/Demo App")
        #expect(paths.logFile.path == "/tmp/lib/Logs/Demo App/Demo App.log")
    }

    @Test func emptyOverrideIsIgnored() {
        let root = URL(fileURLWithPath: "/tmp/lib", isDirectory: true)
        let paths = AppPaths(identity: identity, envPrefix: "DEMO", environment: ["DEMO_SUPPORT_DIR": ""], libraryRoot: root)
        #expect(paths.support.path == "/tmp/lib/Application Support/Demo App")
    }

    @Test func logWritesReadableFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let paths = AppPaths(identity: identity, envPrefix: "DEMO", environment: [:], libraryRoot: dir)
        AppLog.configure(identity: identity, categories: ["app"], paths: paths)
        AppLog.info("app", "hello")
        AppLog.flush()
        let text = try String(contentsOf: paths.logFile, encoding: .utf8)
        #expect(text.contains("INFO"))
        #expect(text.contains("hello"))
    }
}
