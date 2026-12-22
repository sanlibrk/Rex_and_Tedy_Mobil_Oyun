// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "RexGameCore",
    platforms: [.iOS(.v15), .macCatalyst(.v15), .macOS(.v12), .tvOS(.v16)],
    products: [.library(name: "RexGameCore", targets: ["RexGameCore"])],
    targets: [
        .target(name: "RexGameCore"),
        .testTarget(name: "RexGameCoreTests", dependencies: ["RexGameCore"])
    ]
)
