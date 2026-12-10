import Foundation
import FuzzSupport
import Testing

/// Every input saved in `Fuzz/Corpus`, among them the minimised reproducer of every finding, runs through its
/// harness without breaking an invariant, so a fixed finding stays fixed without a fuzzer.
@Suite("Corpus replay")
struct CorpusReplayTests {
    private static let corpus = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Corpus")

    private static func inputs(_ directory: String) throws -> [[UInt8]] {
        let folder = corpus.appendingPathComponent(directory)
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { !$0.lastPathComponent.hasPrefix(".") }
            .map { Array(try Data(contentsOf: $0)) }
    }

    @Test(
        arguments: [
            ("parser", ParserHarness.run), ("render", RenderHarness.run), ("json", JSONHarness.run),
            ("analysis", AnalysisHarness.run), ("filters", FilterHarness.run),
        ] as [(String, @Sendable ([UInt8]) -> Void)])
    func savedInputsKeepEveryInvariant(directory: String, harness: @Sendable ([UInt8]) -> Void) throws {
        for input in try Self.inputs(directory) {
            harness(input)
        }
    }

    @Test func shortAndEmptyInputsRun() {
        for input in [[], [0], [255, 255, 255], Array("{{ a }}".utf8)] as [[UInt8]] {
            ParserHarness.run(input)
            RenderHarness.run(input)
            JSONHarness.run(input)
            AnalysisHarness.run(input)
            FilterHarness.run(input)
        }
    }
}
