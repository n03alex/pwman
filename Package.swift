// swift-tools-version: 5.9
import PackageDescription

#if os(Linux)
let dependencies: [Package.Dependency] = [
    .package(url: "https://github.com/apple/swift-crypto.git", exact: "3.15.1")
]
let crypto: [Target.Dependency] = [.product(name: "Crypto", package: "swift-crypto")]
#else
let dependencies: [Package.Dependency] = []
let crypto: [Target.Dependency] = []
#endif

let package = Package(
    name: "VaultCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "VaultCore", targets: ["VaultCore"])],
    dependencies: dependencies,
    targets: [
        .target(name: "VaultCore", dependencies: crypto, path: "Core"),
        .testTarget(name: "VaultCoreTests", dependencies: ["VaultCore"] + crypto, path: "Tests")
    ]
)
