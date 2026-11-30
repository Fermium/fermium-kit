// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "fermium-kit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "FermiumCore", targets: ["FermiumCore"]),
        .library(name: "FermiumTesting", targets: ["FermiumTesting"]),
        .executable(name: "copycheck", targets: ["copycheck"]),
    ],
    targets: [
        .target(name: "FermiumCore"),
        .target(name: "FermiumTesting", dependencies: ["FermiumCore"]),
        .executableTarget(name: "copycheck", dependencies: ["FermiumTesting"]),
        .testTarget(name: "FermiumCoreTests", dependencies: ["FermiumCore"]),
        .testTarget(name: "FermiumTestingTests", dependencies: ["FermiumTesting"]),
    ],
    swiftLanguageModes: [.v6]
)
