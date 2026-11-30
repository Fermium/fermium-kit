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
    ],
    targets: [
        .target(name: "FermiumCore"),
        .target(name: "FermiumAPI", dependencies: ["FermiumCore"]),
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
