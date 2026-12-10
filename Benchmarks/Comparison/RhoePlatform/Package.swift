// swift-tools-version:6.3
import PackageDescription

// Runs the workloads on RhoeLiquid (github.com/RhoePlatform/RhoeLiquid, Apache-2.0) and on this library.

// Path dependencies are named after their directories, and this repository's checkout may have any name.
let library = String(Context.packageDirectory.split(separator: "/").dropLast(3).last ?? "swift-liquid").lowercased()

let comparisonDependencies: [Target.Dependency] = [
    .product(name: "Liquid", package: library),
    .product(name: "LiquidWorkloads", package: "benchmarks"),
    .product(name: "ComparisonSupport", package: "benchmarks"),
    .product(name: "RhoeLiquid", package: "RhoeLiquid"),
]

let package = Package(
    name: "rhoeliquid-comparison",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(path: "../../.."),
        .package(path: "../.."),
        .package(url: "https://github.com/ordo-one/benchmark.git", from: "1.43.2"),
        .package(url: "https://github.com/RhoePlatform/RhoeLiquid.git", exact: "0.1.1"),
    ],
    targets: [
        .target(name: "RhoeLiquidAdapter", dependencies: comparisonDependencies),
        .executableTarget(name: "RhoeLiquidCheck", dependencies: ["RhoeLiquidAdapter"] + comparisonDependencies),
        .executableTarget(
            name: "RhoeLiquidComparison",
            dependencies: ["RhoeLiquidAdapter", .product(name: "Benchmark", package: "benchmark")]
                + comparisonDependencies,
            path: "Benchmarks/RhoeLiquidComparison",
            plugins: [.plugin(name: "BenchmarkPlugin", package: "benchmark")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
