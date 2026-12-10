// swift-tools-version:6.4
import PackageDescription

// Runs the workloads on Swift-Liquid by Thorsten Fuchs (github.com/ThorFuchs/Swift-Liquid, Apache-2.0) and on this
// library. Its package is also called `swift-liquid`, which SwiftPM cannot tell apart from this repository, so
// `./fetch-engine` clones it under another directory name and it is used by path. Its module is also `Liquid`, so it
// is imported as `ThorFuchsLiquid`.

// Path dependencies are named after their directories, and this repository's checkout may have any name.
let library = String(Context.packageDirectory.split(separator: "/").dropLast(3).last ?? "swift-liquid").lowercased()

let comparisonDependencies: [Target.Dependency] = [
    .product(name: "Liquid", package: library),
    .product(name: "LiquidWorkloads", package: "benchmarks"),
    .product(name: "ComparisonSupport", package: "benchmarks"),
    .product(name: "Liquid", package: "thorfuchs-swift-liquid", moduleAliases: ["Liquid": "ThorFuchsLiquid"]),
]

let package = Package(
    name: "thorfuchs-comparison",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(path: "../../.."),
        .package(path: "../.."),
        .package(url: "https://github.com/ordo-one/benchmark.git", from: "1.43.2"),
        .package(path: ".engines/thorfuchs-swift-liquid"),
    ],
    targets: [
        .target(name: "ThorFuchsAdapter", dependencies: comparisonDependencies),
        .executableTarget(name: "ThorFuchsCheck", dependencies: ["ThorFuchsAdapter"] + comparisonDependencies),
        .executableTarget(
            name: "ThorFuchsComparison",
            dependencies: ["ThorFuchsAdapter", .product(name: "Benchmark", package: "benchmark")]
                + comparisonDependencies,
            path: "Benchmarks/ThorFuchsComparison",
            plugins: [.plugin(name: "BenchmarkPlugin", package: "benchmark")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
