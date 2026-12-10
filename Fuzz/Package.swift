// swift-tools-version:6.0
import PackageDescription

// Coverage-guided fuzzers for the library, a package of their own so the library never gains a build flag or a
// dependency. Each executable is a libFuzzer harness when built with `-sanitize=fuzzer -D FUZZING`, which
// `scripts/fuzz` does in a Linux container, and otherwise a tool that replays the inputs it is given, so a saved
// crash can be run on any machine with `swift run --package-path Fuzz <Harness> <file>…`.

// A path dependency is named after its directory, which is the checkout's name: `swift-liquid` in CI, something else
// in a worktree.
let library = String(Context.packageDirectory.split(separator: "/").dropLast().last ?? "swift-liquid").lowercased()
let liquid = Target.Dependency.product(name: "Liquid", package: library)

let harnesses = ["ParserFuzzer", "RenderFuzzer", "JSONFuzzer", "AnalysisFuzzer", "FilterFuzzer"]

let package = Package(
    name: "swift-liquid-fuzz",
    platforms: [.macOS(.v13)],
    dependencies: [.package(path: "..")],
    targets: [
        .target(name: "FuzzSupport", dependencies: [liquid]),
        .testTarget(name: "FuzzSupportTests", dependencies: ["FuzzSupport", liquid]),
    ]
        + harnesses.map { .executableTarget(name: $0, dependencies: ["FuzzSupport"]) },
    swiftLanguageModes: [.v6]
)
