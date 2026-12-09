// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "swift-liquid",
    platforms: [.macOS(.v13), .iOS(.v16), .tvOS(.v16), .watchOS(.v9)],
    products: [
        .library(name: "Liquid", targets: ["Liquid"]),
    ],
    targets: [
        .target(name: "Liquid"),
        .target(name: "LiquidTestSupport", dependencies: ["Liquid"], path: "Tests/LiquidTestSupport"),
        .testTarget(name: "LiquidTests", dependencies: ["Liquid", "LiquidTestSupport"]),
        .testTarget(name: "EndToEndTests", dependencies: ["Liquid", "LiquidTestSupport"]),
        .testTarget(name: "FuzzTests", dependencies: ["Liquid", "LiquidTestSupport"]),
        .testTarget(name: "ConformanceTests", dependencies: ["Liquid"], resources: [.copy("Resources")]),
        .testTarget(name: "DocumentationTests", dependencies: ["Liquid"]),
    ],
    swiftLanguageModes: [.v6]
)
