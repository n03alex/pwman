// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VaultCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "VaultCore", targets: ["VaultCore"])],
    targets: [
        .target(name: "VaultCore", path: "Core"),
        .testTarget(name: "VaultCoreTests", dependencies: ["VaultCore"], path: "Tests")
    ]
)
