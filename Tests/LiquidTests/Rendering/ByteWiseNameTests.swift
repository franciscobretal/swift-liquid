import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Every name and key the renderer hashes or matches is compared by its bytes, as Ruby does, and in one pass:
/// `String` compares by canonical equivalence, which for a run of combining marks of mixed classes takes time that
/// grows with the square of the run. A 145-byte template that built 800 KB of `U+0301 U+0316` and read a variable by
/// it rendered after 49.6 s of CPU with the default limits.
@Suite("Byte-wise names")
struct ByteWiseNameTests {
    private static let precomposed = "\u{E9}"
    private static let decomposed = "e\u{301}"
    /// Combining marks of two classes, in the order canonical ordering would swap.
    private static let mixedMarks = String(repeating: "\u{301}\u{316}", count: 100_000)

    @Test func variablesGlobalsAndLoopFieldsMatchByBytes() throws {
        let globals: [String: LiquidValue] = [
            Self.precomposed: "global", "p": .string(Self.precomposed), "d": .string(Self.decomposed),
        ]
        #expect(try Rendering.render("{{ [p] }}|{{ [d] }}", globals) == "global|")
        let custom = try Environment(limits: .untimed, syntax: .lax, tags: [RepeatBlock.self])
        #expect(try Rendering.render("{% repeat 1 %}{{ [p] }}{% endrepeat %}", globals, in: custom) == "global")
        #expect(try Rendering.render("{% for i in (1..1) %}{{ forloop[d] }}{% endfor %}", globals) == "")
    }

    @Test func cycleGroupsAndUniqTellPrecomposedAndDecomposedApart() throws {
        let globals: [String: LiquidValue] = ["p": .string(Self.precomposed), "d": .string(Self.decomposed)]
        #expect(try Rendering.render("{% cycle p: 1, 2 %}{% cycle d: 1, 2 %}", globals) == "11")
        #expect(
            try Rendering.render(
                "{{ list | uniq | size }}", ["list": [.string(Self.precomposed), .string(Self.decomposed)]]) == "2")
        #expect(
            try Rendering.render(
                "{{ list | uniq | size }}", ["list": [[.string(Self.precomposed)], [.string(Self.decomposed)]]]) == "2")
    }

    @Test func valuesAreEqualAndHashAlikeOnlyWithTheSameBytes() {
        #expect(LiquidValue.string(Self.precomposed) != .string(Self.decomposed))
        #expect(Set([LiquidValue.string(Self.precomposed), .string(Self.decomposed)]).count == 2)
        #expect(LiquidValue.string(Self.decomposed) == .string("e" + "\u{301}"))
        #expect(LiquidValue.safe("a") != .string("a"))
        #expect(LiquidObject([("k", .string(Self.precomposed))]) != LiquidObject([("k", .string(Self.decomposed))]))
    }

    @Test(arguments: [
        "{% assign r = [b] %}", "{% assign r = o[b] %}", "{% for i in (1..1) %}{% assign r = forloop[b] %}{% endfor %}",
        "{% cycle b: 1, 2 %}", "{% assign r = list | uniq %}", "{% if b == c %}{% endif %}", "{{ b | size }}",
    ])
    func longRunsOfCombiningMarksAreReadInOnePass(template: String) throws {
        let globals: [String: LiquidValue] = [
            "b": .string(Self.mixedMarks), "c": .string(Self.mixedMarks + "x"), "o": ["k": 1],
            "list": [.string(Self.mixedMarks), .string(Self.mixedMarks)],
        ]
        let elapsed = try ContinuousClock().measure { _ = try Rendering.render(template, globals) }
        #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
    }

    @Test func analysisTellsLongLiteralsApartInOnePass() throws {
        let key = "'" + Self.mixedMarks + "'"
        let source = "{{ a[\(key)] }}{% render \(key) %}"
        let template = try Environment(limits: .untimed).parse(source)
        var analysis: TemplateAnalysis?
        let elapsed = ContinuousClock().measure { analysis = template.analyze(followingPartials: true) }
        #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
        #expect(analysis?.variables.count == 1)
    }
}
