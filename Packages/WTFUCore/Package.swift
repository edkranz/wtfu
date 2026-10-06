// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WTFUCore",
    platforms: [.iOS("26.1"), .macOS(.v15)],
    products: [.library(name: "WTFUCore", targets: ["WTFUCore"])],
    targets: [
        .target(name: "WTFUCore"),
        .testTarget(name: "WTFUCoreTests", dependencies: ["WTFUCore"]),
    ]
)
