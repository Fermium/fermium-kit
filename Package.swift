// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "fermium-kit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "FermiumAPI", targets: ["FermiumAPI"]),
        .library(name: "FermiumCore", targets: ["FermiumCore"]),
        .library(name: "FermiumTesting", targets: ["FermiumTesting"]),
        .library(name: "FermiumUI", targets: ["FermiumUI"]),
        .library(name: "FermiumUpdates", targets: ["FermiumUpdates"]),
        .executable(name: "copycheck", targets: ["copycheck"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", from: "2.28.0"),
        .package(url: "https://github.com/apple/swift-http-types.git", from: "1.3.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "0.12.1"),
    ],
    targets: [
        .target(name: "FermiumCore"),
        .target(name: "FermiumAPI", dependencies: [
            "FermiumCore",
            .product(name: "Hummingbird", package: "hummingbird"),
            .product(name: "HTTPTypes", package: "swift-http-types"),
            .product(name: "Logging", package: "swift-log"),
            .product(name: "MCP", package: "swift-sdk"),
        ]),
        .target(name: "FermiumTesting", dependencies: ["FermiumCore"]),
        .target(name: "FermiumUI", dependencies: ["FermiumCore"]),
        .target(name: "FermiumUpdates", dependencies: [
            "FermiumUI",
            .product(name: "Sparkle", package: "Sparkle", condition: .when(platforms: [.macOS])),
        ]),
        .executableTarget(name: "copycheck", dependencies: ["FermiumTesting"]),
        .testTarget(name: "FermiumAPITests", dependencies: ["FermiumAPI"], resources: [.copy("Fixtures")]),
        .testTarget(name: "FermiumCoreTests", dependencies: ["FermiumCore"]),
        .testTarget(name: "FermiumUITests", dependencies: ["FermiumUI"]),
        .testTarget(name: "FermiumUpdatesTests", dependencies: ["FermiumUpdates"]),
        .testTarget(name: "FermiumTestingTests", dependencies: ["FermiumTesting"]),
    ],
    swiftLanguageModes: [.v6]
)
