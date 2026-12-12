// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WeSearchCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "WeSearchCore", targets: ["WeSearchCore"])],
    targets: [
        .target(name: "WeSearchCore", resources: [.process("Resources")]),
        .testTarget(name: "WeSearchCoreTests", dependencies: ["WeSearchCore"]),
    ]
)
