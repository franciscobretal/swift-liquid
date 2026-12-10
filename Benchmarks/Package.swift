// swift-tools-version:6.3
import PackageDescription

// The benchmarks are a package of their own so that the library never gains a dependency. They need Swift 6.3 or
// later, which package-benchmark requires to count allocations without jemalloc; the library itself builds on 6.0.

// A path dependency is named after its directory, which is the checkout's name: `swift-liquid` in CI, something else
// in a worktree.
let library = String(Context.packageDirectory.split(separator: "/").dropLast().last ?? "swift-liquid").lowercased()

let package = Package(
    name: "swift-liquid-benchmarks",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "LiquidWorkloads", targets: ["LiquidWorkloads"]),
        .library(name: "ComparisonSupport", targets: ["ComparisonSupport"]),
    ],
    dependencies: [
        .package(path: ".."),
        .package(url: "https://github.com/ordo-one/benchmark.git", from: "1.43.2"),
    ],
    targets: [
        .target(
            name: "LiquidWorkloads",
            dependencies: [.product(name: "Liquid", package: library)]
        ),
        .target(
            name: "ComparisonSupport",
            dependencies: [
                "LiquidWorkloads",
                .product(name: "Liquid", package: library),
                .product(name: "Benchmark", package: "benchmark"),
            ]
        ),
        .executableTarget(
            name: "LiquidBenchmarks",
            dependencies: [
                "LiquidWorkloads",
                .product(name: "Liquid", package: library),
                .product(name: "Benchmark", package: "benchmark"),
            ],
            path: "Benchmarks/LiquidBenchmarks",
            plugins: [.plugin(name: "BenchmarkPlugin", package: "benchmark")]
        ),
        .testTarget(
            name: "LiquidWorkloadsTests",
            dependencies: ["LiquidWorkloads", .product(name: "Liquid", package: library)]
        ),
    ],
    swiftLanguageModes: [.v6]
)
