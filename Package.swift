// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "RexGameCore",
    platforms: [.iOS(.v15)],
    products: [.library(name: "RexGameCore", targets: ["RexGameCore"])],
    targets: [
        .target(name: "RexGameCore"),
        .testTarget(name: "RexGameCoreTests", dependencies: ["RexGameCore"])
    ]
)
