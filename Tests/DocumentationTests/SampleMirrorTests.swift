import Testing

/// The documentation cannot drift from the code: every Swift sample in the README, the DocC catalog and the `///`
/// comments of `Sources/` is compiled and checked by a test in this target, unless it is marked
/// `<!-- untested: reason -->` because it is not library code, as the package manifest in the README is not.
@Suite("Documentation samples")
struct SampleMirrorTests {
    @Test func everyTestedSampleIsMirroredInATest() throws {
        let testFiles = try SampleExtractor.testFiles().map(SampleMirror.comparableTestLines)
        let samples = try SampleExtractor.allSamples().filter { $0.untestedReason == nil }
        for sample in samples where !testFiles.contains(where: { SampleMirror.contains($0, sample) }) {
            Issue.record("not mirrored in Tests/DocumentationTests: \(sample)")
        }
        #expect(samples.count >= 9, "the README alone has nine tested samples")
    }

    @Test func everyUntestedSampleSaysWhy() throws {
        let untested = try SampleExtractor.allSamples().filter { $0.untestedReason != nil }
        for sample in untested where sample.untestedReason?.isEmpty ?? true {
            Issue.record("an untested sample needs a reason: \(sample)")
        }
        #expect(
            untested.allSatisfy { $0.untestedReason == "package manifest" },
            "only a package manifest, which is not library code, goes untested")
    }

    @Test func samplesAreFoundOnlyInsideSwiftFences() {
        let lines = [
            "text", "```swift", "  let a = 1", "", "```", "```bash", "swift build", "```", "<!-- untested: planned -->",
            "```swift", "x()", "```",
        ]
        let samples = SampleExtractor.samples(in: lines, file: "doc.md")
        #expect(samples.map(\.comparableLines) == [["let a = 1"], ["x()"]])
        #expect(samples.map(\.untestedReason) == [nil, "planned"])
        #expect(samples.map(\.line) == [2, 10])
    }

    @Test func mirroringIgnoresIndentationImportsAndAssertions() {
        let sample = CodeSample(
            file: "doc.md", line: 1, lines: ["import Liquid", "", "let a = 1", "    let b = a"], untestedReason: nil)
        let test = SampleMirror.comparableTestLines([
            "import Liquid", "  let a = 1", "  #expect(a == 1)", "", "let b = a",
        ])
        #expect(SampleMirror.contains(test, sample))
        let reordered = SampleMirror.comparableTestLines(["let b = a", "let a = 1"])
        #expect(!SampleMirror.contains(reordered, sample))
    }

    @Test func documentationCommentsAreReadWithoutTheirSlashes() {
        #expect(SampleExtractor.documentationText("    /// ```swift") == " ```swift")
        #expect(SampleExtractor.documentationText("let a = 1") == "")
    }

    @Test func assertionsWrappedOverSeveralLinesAreLeftOut() {
        let test = SampleMirror.comparableTestLines([
            "print(error)", "#expect(", "\"\\(error)\" == \"a (b\"", ")", "// a (b", "}",
        ])
        #expect(test == ["print(error)", "// a (b", "}"])
        #expect(SampleMirror.parenthesisBalance(#"f("(", g(x)"#) == 1)
    }
}
