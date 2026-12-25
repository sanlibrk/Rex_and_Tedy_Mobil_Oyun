// swift-tools-version: 5.7
import PackageDescription
let package = Package(name: "RexAndroid", products: [.library(name: "RexBridge", type: .dynamic, targets: ["RexBridge"])], targets: [.target(name: "RexGameCore"), .target(name: "RexBridge", dependencies: ["RexGameCore"])])
