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

    /// The Kelvin sign is canonically equivalent to the letter K, so `String` holds them equal, and one is ASCII:
    /// the comparisons that skip the byte check for ASCII text must still tell them apart.
    private static let kelvin = "\u{212A}"

    @Test func aNameEquivalentToAnASCIINameIsAnotherName() throws {
        #expect(Self.kelvin == "K")
        let kelvinKey = LiquidValue.object(LiquidObject([(Self.kelvin, .string("kelvin"))]))
        let both = LiquidValue.object(LiquidObject([(Self.kelvin, .string("kelvin")), ("K", .string("letter"))]))
        let letterKey = LiquidValue.object(LiquidObject([("K", .string("letter"))]))
        let globals: [String: LiquidValue] = [
            "kelvin": kelvinKey, "both": both, "letter": letterKey, Self.kelvin: "global", "name": .string(Self.kelvin),
        ]
        #expect(try Rendering.render("{{ kelvin.K }}|{{ both.K }}|{{ letter.K }}", globals) == "|letter|letter")
        let bracketed = "{{ kelvin['\(Self.kelvin)'] }}|{{ both['\(Self.kelvin)'] }}|{{ letter['\(Self.kelvin)'] }}"
        #expect(try Rendering.render(bracketed, globals) == "kelvin|kelvin|")
        #expect(
            try Rendering.render("{{ kelvin[name] }}|{{ both[name] }}|{{ letter[name] }}", globals) == "kelvin|kelvin|")
        // The loop variable `K` is not what the Kelvin sign reads, here the global.
        #expect(
            try Rendering.render("{% for K in (1..2) %}{{ K }}{{ ['\(Self.kelvin)'] }} {% endfor %}", globals)
                == "1global 2global ")
    }

    /// A dictionary of globals holds one of the two, since `String` holds them equal; whichever it holds is read
    /// only by its own bytes.
    @Test func aGlobalNamedByTheKelvinSignIsNotTheGlobalK() throws {
        let kelvinOnly: [String: LiquidValue] = [Self.kelvin: "kelvin", "name": .string(Self.kelvin)]
        #expect(try Rendering.render("{{ K }}|{{ ['K'] }}", kelvinOnly) == "|")
        #expect(try Rendering.render("{{ ['\(Self.kelvin)'] }}|{{ [name] }}", kelvinOnly) == "kelvin|kelvin")
        #expect(try Rendering.render("{% increment K %}{% increment K %}", [Self.kelvin: 5]) == "01")
        #expect(try Rendering.render("{% increment K %}{% increment K %}", ["K": 5]) == "56")
        let letterOnly: [String: LiquidValue] = ["K": "letter", "name": .string(Self.kelvin)]
        #expect(try Rendering.render("{{ K }}|{{ [name] }}|{{ ['\(Self.kelvin)'] }}", letterOnly) == "letter||")
    }

    /// A host's global named by a long run of combining marks after an ASCII letter: `String` would normalise it
    /// each time an ASCII name landed beside it in the globals. A 20-iteration loop took 8 to 16 s, unscored.
    @Test func readingBesideAGlobalNamedByCombiningMarksTakesOnePass() throws {
        let hostile = "a" + String(repeating: "\u{301}\u{316}", count: 20_000)
        let globals: [String: LiquidValue] = [hostile: "hostile", "name": .string(hostile)]
        let names = (0..<64).map { "{{ v\($0) }}{% increment c\($0) %}" }.joined()
        let source = "{% for i in (1..20) %}\(names){% endfor %}{{ [name] }}"
        var rendered = ""
        let elapsed = try ContinuousClock().measure { rendered = try Rendering.render(source, globals) }
        #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
        #expect(rendered.hasSuffix("hostile"))
    }

    @Test func objectKeysMatchByBytesHoweverManyTheObjectHolds() throws {
        for count in [1, 8, 9, 40] {
            var pairs: [(String, LiquidValue)] = (0..<count - 1).map { ("key\($0)", .int($0)) }
            pairs.append((Self.precomposed, .string("precomposed")))
            let object = LiquidValue.object(LiquidObject(pairs))
            let ascii = LiquidValue.object(LiquidObject(pairs.dropLast() + [("e", .string("plain"))]))
            let globals: [String: LiquidValue] = ["o": object, "a": ascii, "d": .string(Self.decomposed)]
            let source = "{{ o['\(Self.precomposed)'] }}|{{ o['\(Self.decomposed)'] }}|{{ o[d] }}|{{ o.e }}|{{ a.e }}"
            #expect(try Rendering.render(source, globals) == "precomposed||||plain", "with \(count) keys")
            #expect(
                try Rendering.render("{{ a['\(Self.precomposed)'] }}|{{ a.key0 }}", globals) == (count > 1 ? "|0" : "|")
            )
        }
    }

    @Test func aLoopObjectIsReadOnlyByItsExactName() throws {
        let globals: [String: LiquidValue] = ["forloo": "x", "forloops": "y", "tablerowloo": "z"]
        let source = "{% for i in (1..1) %}{{ forloop.index }}{{ forloo }}{{ forloops }}{{ tablerowloop }}{% endfor %}"
        #expect(try Rendering.render(source, globals) == "1xy")
        let row = "{% tablerow i in (1..1) %}{{ tablerowloop.index }}{{ tablerowloo }}{{ forloop }}{% endtablerow %}"
        #expect(try Rendering.render(row, globals).contains("1z<"))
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
