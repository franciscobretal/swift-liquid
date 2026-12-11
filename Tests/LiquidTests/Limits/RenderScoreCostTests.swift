import Liquid
import LiquidTestSupport
import Testing

/// Work whose time grows with something a node's single point does not see is scored in proportion to it, so the
/// default score bounds a render's time whatever the template does.
@Suite("Render score costs")
struct RenderScoreCostTests {
    private func nestedLoops(_ count: Int, around inner: String) -> String {
        String(repeating: "{% for a in (1..1) %}", count: count) + inner
            + String(repeating: "{% endfor %}", count: count)
    }

    /// How many times a test coerces a long string to a number.
    private static let coercions = LimitTiming.checksDefaultLimitTime ? 100_000 : 1_000

    /// A tenth of the default render score, for work a debug build does much more slowly than a release build: the
    /// default score stops it within the budget in a release build.
    private static let tenthOfTheScore = LiquidLimits(maxRenderScore: 1_000_000, maxRenderDuration: nil)

    /// Renders `source` and expects the score to stop it within `budget` seconds.
    private func expectStopsAtTheScore(
        _ source: String, _ globals: [String: LiquidValue] = [:], in environment: Environment = Rendering.environment(),
        within budget: Double = LimitTiming.budget, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure { error = Rendering.error(source, globals, in: environment) }
        #expect(error?.kind == .limitExceeded(.renderScore), sourceLocation: sourceLocation)
        if LimitTiming.checksDefaultLimitTime {
            #expect(elapsed < .seconds(budget), "took \(elapsed)", sourceLocation: sourceLocation)
        }
    }

    @Test func aReadScoresEachScopeItSearchesPastTheFirstTwo() throws {
        for depth in [1, 2, 20, 90] {
            let deep = try #require(Scoring.score(of: nestedLoops(depth, around: "{{ x }}")))
            let near = try #require(Scoring.score(of: nestedLoops(depth, around: "{{ a }}")))
            // The template's scope and one per loop: `x` is searched for in all of them, `a` in the innermost.
            #expect(deep - near == max(0, depth + 1 - 2), "at depth \(depth)")
        }
    }

    @Test func aReadFoundInAnOuterScopeScoresTheScopesItPassed() throws {
        let outer = try #require(Scoring.score(of: "{% assign x = 1 %}" + nestedLoops(10, around: "{{ x }}")))
        let inner = try #require(Scoring.score(of: "{% assign x = 1 %}" + nestedLoops(10, around: "{{ a }}")))
        // `x` is found in the template's scope after passing the ten loops' scopes.
        #expect(outer - inner == 10 - 2)
    }

    @Test(arguments: ["render", "include"])
    func enteringAPartialScoresSixteenPointsEachTime(tag: String) throws {
        let partials = ["p": "x"]
        let once = try #require(Scoring.score(of: "{% \(tag) 'p' %}", partials: partials))
        let twice = try #require(Scoring.score(of: "{% \(tag) 'p' %}{% \(tag) 'p' %}", partials: partials))
        let text = try #require(Scoring.score(of: "x"))
        // The second time: its tag, the entry, and the partial's text; it is parsed only the first time.
        #expect(twice - once == 1 + 16 + text)
    }

    /// A graph of tiny partials, each rendering the next many times, once took seconds of CPU before the default
    /// score stopped it. It fails with the score, at the default limits, in a fraction of a second.
    @Test(arguments: ["render", "include"], [2, 10])
    func partialFanOutStopsAtTheDefaultScoreQuickly(tag: String, fanOut: Int) {
        var partials: [String: String] = [:]
        for level in 0..<30 {
            partials["p\(level)"] = String(repeating: "{% \(tag) 'p\(level + 1)' %}", count: fanOut)
        }
        partials["p30"] = "x"
        expectStopsAtTheScore("{% \(tag) 'p0' %}", in: Rendering.environment(partials: partials))
    }

    /// Reads deep inside nested loops once searched a hundred scopes for one point each.
    @Test func deepReadsInALongLoopStopAtTheDefaultScoreQuickly() {
        let source = nestedLoops(98, around: "{% for i in (1..1000000) %}{{ missing }}{% endfor %}")
        expectStopsAtTheScore(source)
    }

    /// `size` counts a string's characters by reading all of it, and took 14 s in a release build on 1,000 calls on
    /// a 7 MB string with no limit reached.
    @Test func sizeOfAStringScoresItsBytes() throws {
        let short = try #require(Scoring.score(of: "{{ s | size }}", ["s": "abc"]))
        let long = try #require(
            Scoring.score(of: "{{ s | size }}", ["s": .string(String(repeating: "a", count: 32_000))]))
        #expect(long - short == 32_000 / 32)
        let big = LiquidValue.string(String(repeating: "a", count: 7_000_000))
        expectStopsAtTheScore(
            "{% for i in (1..1000) %}{% assign n = s | size %}{% endfor %}", ["s": big], within: LimitTiming.textBudget)
    }

    /// A filter that reads a collection as text writes its inspection a character at a time; calls on an array of
    /// a million elements took 0.2 s each, scored as a copy of the text, and ran 8 s before the score stopped them.
    @Test func inspectingACollectionScoresEachValueAndItsText() throws {
        let elements: LiquidValue = .array((0..<1_000).map { .int($0 % 10) })
        let score = try #require(Scoring.score(of: "{% assign t = a | split: 'x' %}", ["a": elements]))
        // 1,001 values visited, and 2,998 bytes of `[0, 1, …]` at a point per 4 bytes.
        #expect(score >= 1_001 + 2_998 / 4)
        let million = LiquidValue.array((0..<1_000_000).map { .string("v\($0 % 1000)") })
        expectStopsAtTheScore(
            "{% for i in (1..1000) %}{% assign t = a | split: 'x' %}{% endfor %}", ["a": million],
            within: LimitTiming.textBudget)
    }

    /// The extra points `template` scores over `baseline`, with the same globals.
    private func extra(_ template: String, over baseline: String, _ globals: [String: LiquidValue] = [:]) throws -> Int
    {
        try #require(Scoring.score(of: template, globals)) - #require(Scoring.score(of: baseline, globals))
    }

    /// `date` expands each directive by building strings: `%x` repeated over a long format took 5 s at the default
    /// limits in a release build, and padding of thousands of bytes was charged nothing.
    @Test func eachDateDirectiveAndItsPaddingScore() throws {
        let hundred = String(repeating: "%Y", count: 100)
        #expect(try extra("{% assign r = 0 | date: '\(hundred)' %}", over: "{% assign r = 0 | date: 'Y' %}") >= 600)
        // A composite scores for itself and each directive it stands for.
        #expect(try extra("{% assign r = 0 | date: '%x' %}", over: "{% assign r = 0 | date: '%Y' %}") >= 18)
        #expect(try extra("{% assign r = 0 | date: '%8000Y' %}", over: "{% assign r = 0 | date: '%Y' %}") >= 1_000)
    }

    /// Arithmetic on floats is done on exact decimals of up to 128 digits: a loop of it took 11 s with no deadline.
    @Test func arithmeticOnFloatsScoresEachFloat() throws {
        #expect(try extra("{% assign r = 1.5 | times: 2.5 %}", over: "{% assign r = 1 | times: 2 %}") == 20)
        #expect(try extra("{% assign r = 1.5 | round: 1 %}", over: "{% assign r = 1 | round: 1 %}") == 10)
    }

    /// A string read as a float of more than 19 digits scores a point for every 4 bytes of it, wherever a filter
    /// reads it; a shorter one, an integer and other text score nothing more.
    @Test func readingALongDecimalStringScoresItsLength() throws {
        let long = LiquidValue.string("0." + String(repeating: "9", count: 126))
        let medium = LiquidValue.string("-1234567890123456.123456")
        let short = LiquidValue.string("-12345678901234.12345")
        for filter in ["abs", "ceil", "floor", "at_least: 0", "at_most: 0", "sum"] {
            let base = try #require(Scoring.score(of: "{% assign r = s | \(filter) %}", ["s": short]))
            #expect(try #require(Scoring.score(of: "{% assign r = s | \(filter) %}", ["s": long])) - base >= 32)
            // 24 bytes at eight times their length are 192 bytes of text: six points, give or take the rounding.
            let medium = try #require(Scoring.score(of: "{% assign r = s | \(filter) %}", ["s": medium]))
            #expect((5...7).contains(medium - base), "\(filter)")
        }
        let floats = try #require(Scoring.score(of: "{% assign r = s | plus: s %}", ["s": short]))
        #expect(try #require(Scoring.score(of: "{% assign r = s | plus: s %}", ["s": long])) - floats >= 64)
        #expect(try #require(Scoring.score(of: "{% assign r = 1 | plus: s %}", ["s": long])) - floats >= 32 - 10)
        #expect(
            try extra("{% assign r = 1.5 | round: s %}", over: "{% assign r = 1.5 | round: 1 %}", ["s": long]) >= 32)
        // Text that is not a decimal is read by its leading integer, at no further score.
        let digits = LiquidValue.string(String(repeating: "9", count: 18) + String(repeating: " ", count: 110))
        let integer = try #require(Scoring.score(of: "{% assign r = s | abs %}", ["s": digits]))
        let one = try #require(Scoring.score(of: "{% assign r = s | abs %}", ["s": "7"]))
        #expect(integer - one <= 4)
    }

    /// The score stops every filter that reads a number before it reads a long decimal it has no points left for,
    /// as its input or as its argument.
    @Test(arguments: [
        "s | abs", "s | ceil", "s | floor", "s | round", "s | round: 2", "1.5 | round: s", "s | plus: 1",
        "1 | plus: s", "s | minus: 1", "1 | minus: s", "s | times: 2", "2 | times: s", "s | divided_by: 2",
        "2 | divided_by: s", "s | modulo: 2", "2 | modulo: s", "s | at_least: 1", "1 | at_least: s", "s | at_most: 1",
        "1 | at_most: s", "s | sum", "list | sum", "rows | sum: 'n'",
    ])
    func aLongDecimalStringPastTheScoreIsNotRead(expression: String) throws {
        let text = LiquidValue.string("0." + String(repeating: "9", count: 126))
        let globals: [String: LiquidValue] = ["s": text, "list": [1, text], "rows": [["n": 1], ["n": text]]]
        let source = "{% assign r = \(expression) %}"
        let score = try #require(Scoring.score(of: source, globals))
        let enough = Rendering.environment(limits: LiquidLimits(maxRenderScore: score, maxRenderDuration: nil))
        #expect(try Rendering.render(source, globals, in: enough) == "")
        // The decimal alone scores 32 points: with 8 fewer than the render takes, it is not read.
        let short = Rendering.environment(limits: LiquidLimits(maxRenderScore: score - 8, maxRenderDuration: nil))
        #expect(Rendering.error(source, globals, in: short)?.kind == .limitExceeded(.renderScore))
        let plain = try #require(
            Scoring.score(of: source, ["s": "0.5", "list": [1, "0.5"], "rows": [["n": 1], ["n": "0.5"]]]))
        #expect(score - plain >= 32, "\(expression)")
    }

    /// Reading a string of up to 128 bytes as a float divides whole numbers of hundreds of bits, which the points
    /// its length scores pay for: the default score stops a loop of the longest ones in time, in any filter.
    @Test(
        arguments: [(0, 126), (113, 14), (63, 64), (1, 126)], ["plus: t", "at_most: t", "abs"])
    func readingTheLongestDecimalStringsStopsAtTheScore(digits: (whole: Int, fraction: Int), filter: String) {
        let (whole, fraction) = digits
        let wholeDigits = whole == 0 ? "0" : String(repeating: "9", count: whole)
        let text = wholeDigits + "." + String(repeating: "9", count: fraction)
        #expect(text.utf8.count == 128)
        // A debug build divides tens of times more slowly, and the score stops it all the same.
        let limits = LimitTiming.checksDefaultLimitTime ? LiquidLimits.untimed : Self.tenthOfTheScore
        expectStopsAtTheScore(
            "{% for i in (1..1000000) %}{% assign r = s | \(filter) %}{% endfor %}",
            ["s": .string(text), "t": .string("-" + String(text.dropLast()))],
            in: Rendering.environment(limits: limits))
    }

    /// Finding a float's shortest digits costs several nodes' time, wherever the float is written as text.
    @Test func writingAFloatAsTextScores() throws {
        #expect(try extra("{{ 1.5 }}", over: "{{ 1 }}") == 6)
        #expect(try extra("{{ a }}", over: "{{ b }}", ["a": [1.5, 2.5], "b": [1, 2]]) >= 12)
        #expect(try extra("{% assign r = 1.5 | append: 'x' %}", over: "{% assign r = 1 | append: 'x' %}") >= 6)
        #expect(
            try extra("{% assign r = a | join %}", over: "{% assign r = b | join %}", ["a": [[1.5]], "b": [[1]]]) >= 6)
    }

    /// Case mapping, Base64 decoding and removing HTML cost several times what reading text does.
    @Test func textFiltersScoreTheirWork() throws {
        let accents: LiquidValue = .string(String(repeating: "é", count: 4_000))
        let ascii: LiquidValue = .string(String(repeating: "e", count: 8_000))
        #expect(try extra("{% assign r = s | upcase %}", over: "{% assign r = s %}", ["s": accents]) >= 1_000)
        #expect(
            try extra("{% assign r = s | capitalize %}", over: "{% assign r = s | downcase %}", ["s": ascii]) >= 990)
        let base64: LiquidValue = .string(String(repeating: "QUJD", count: 2_000))
        #expect(try extra("{% assign r = s | base64_decode %}", over: "{% assign r = s %}", ["s": base64]) >= 1_000)
        #expect(try extra("{% assign r = '' | strip_html %}", over: "{% assign r = '' | strip %}") >= 4)
    }

    /// A `cycle` without a group finds its position by the text of its literal values, hashed on every run: with
    /// 50,000 values, 100,000 runs took 88 s in a release build with no limit reached.
    @Test func aCycleScoresTheTextOfItsKey() throws {
        let short = try #require(Scoring.score(of: "{% cycle 'a', 'b' %}"))
        let values = (0..<1_000).map { "'v\($0)'" }.joined(separator: ", ")
        let long = try #require(Scoring.score(of: "{% cycle \(values) %}"))
        #expect(long - short >= values.utf8.count / 32 - 1)
        let huge = (0..<50_000).map { "'v\($0)'" }.joined(separator: ", ")
        expectStopsAtTheScore("{% for i in (1..100000) %}{% cycle \(huge) %}{% endfor %}")
    }

    /// Every `for` loop records where it ended under the text of its variable and collection, hashed each time it
    /// starts: a loop over a 500 KB literal, started 400,000 times, took two minutes in a release build.
    @Test func aLoopScoresTheTextItIsRecordedUnder() throws {
        let literal = String(repeating: "a", count: 3_200)
        let short = try #require(Scoring.score(of: "{% for x in 'a' %}{% endfor %}"))
        let long = try #require(Scoring.score(of: "{% for x in '\(literal)' %}{% endfor %}"))
        #expect(long - short == 100)
        let huge = String(repeating: "a", count: 500_000)
        expectStopsAtTheScore("{% for i in (1..400000) %}{% for x in '\(huge)' %}{% endfor %}{% endfor %}")
    }

    /// A name from the template is hashed whole each time it is looked up or stored. With a 500 KB name, 4,000 reads
    /// took 2.5 s in a release build, 4,000 `render` calls 28 s, and 4,000 `increment`s 2.7 s, with no limit near.
    @Test(arguments: [
        "{{ NAME }}", "{% assign NAME = 1 %}", "{% capture NAME %}{% endcapture %}", "{% increment NAME %}",
        "{% render 'NAME' %}", "{% render 'p', NAME: 1 %}", "{% include 'NAME' %}",
        "{% for NAME in (1..2) %}{% endfor %}", "{% tablerow NAME in (1..2) %}{% endtablerow %}",
        "{% include 'p', NAME: 1 %}", "{% render 'p' with 1 as NAME %}", "{% render 'p' for (1..2) as NAME %}",
        "{% include 'p' with 1 as NAME %}", "{% include 'p' for (1..2) as NAME %}",
    ])
    func longNamesScoreTheirText(template: String) throws {
        let partials = ["p": "", "a": "", String(repeating: "a", count: 3_200): ""]
        let short = try #require(
            Scoring.score(of: template.replacingOccurrences(of: "NAME", with: "a"), partials: partials))
        let long = try #require(
            Scoring.score(
                of: template.replacingOccurrences(of: "NAME", with: String(repeating: "a", count: 3_200)),
                partials: partials))
        #expect(long - short >= 100)
        let huge = String(repeating: "a", count: 500_000)
        let environment = Rendering.environment(partials: ["p": "", huge: ""])
        let source =
            "{% for i in (1..400000) %}" + template.replacingOccurrences(of: "NAME", with: huge) + "{% endfor %}"
        expectStopsAtTheScore(source, in: environment, within: LimitTiming.textBudget)
    }

    /// A key is hashed whole, or compared, to find it. A 2 MiB key mapped over 2,000 objects took 7 s for one call
    /// in a release build, and a 4 MiB key read from a loop object millisecond after millisecond, for no points.
    @Test(arguments: [
        "{{ o[k] }}", "{% if o contains k %}{% endif %}", "{{ list | map: k | size }}",
        "{{ list | where: k | size }}", "{% for x in (1..1) %}{% assign f = forloop %}{% endfor %}{{ f[k] }}",
        "{{ self[k] }}", "{{ self | map: k | size }}",
    ])
    func keysScoreTheirText(template: String) throws {
        let object = LiquidValue.object(LiquidObject((0..<20).map { ("k\($0)", .int($0)) }))
        func score(_ key: String) -> Int? {
            Scoring.score(of: template, ["o": object, "list": [object, object], "k": .string(key)])
        }
        let short = try #require(score("a"))
        let long = try #require(score(String(repeating: "a", count: 3_200)))
        #expect(long - short >= 100)
        let huge = LiquidValue.string(String(repeating: "a", count: 2 << 20))
        let list = LiquidValue.array(Array(repeating: object, count: 2_000))
        expectStopsAtTheScore(
            "{% for i in (1..1000000) %}\(template){% endfor %}", ["o": object, "list": list, "k": huge])
    }

    /// Each step of a path is a lookup: `{{ i.size.size… }}` with 200,000 steps took 1.4 ms per iteration in a
    /// release build for two points.
    @Test func eachStepOfAPathScoresAPoint() throws {
        let short = try #require(Scoring.score(of: "{{ i }}", ["i": 1]))
        let long = try #require(Scoring.score(of: "{{ i.size.size.size }}", ["i": 1]))
        #expect(long - short == 3)
        let steps = String(repeating: ".size", count: 100_000)
        expectStopsAtTheScore("{% for i in (1..1000000) %}{{ i\(steps) }}{% endfor %}")
    }

    /// Binding a partial's keyword arguments is a hash insertion each: 90,000 arguments took 7.5 ms per `render`
    /// in a release build for a few points.
    @Test(arguments: ["render", "include"])
    func eachPartialArgumentScoresAPoint(tag: String) throws {
        let arguments = (0..<100).map { "a\($0): 1" }.joined(separator: ", ")
        let none = try #require(Scoring.score(of: "{% \(tag) 'p' %}", partials: ["p": ""]))
        let many = try #require(Scoring.score(of: "{% \(tag) 'p', \(arguments) %}", partials: ["p": ""]))
        #expect(many - none >= 100)
        let huge = (0..<90_000).map { "a\($0): 1" }.joined(separator: ",")
        // A tenth of the default score, which a debug build spends ten times slower than a release build.
        expectStopsAtTheScore(
            "{% for i in (1..1000000) %}{% \(tag) 'p', \(huge) %}{% endfor %}",
            in: Rendering.environment(limits: Self.tenthOfTheScore, partials: ["p": ""]))
    }

    /// Building a loop object whole builds its `parentloop` chain: inside 99 nested loops, each
    /// `{% assign x = forloop %}` took 3 ms of a release build for a point.
    @Test func aLoopObjectScoresEachFieldOfItsChain() throws {
        let shallow = try #require(Scoring.score(of: nestedLoops(1, around: "{% assign x = forloop %}")))
        let deep = try #require(Scoring.score(of: nestedLoops(10, around: "{% assign x = forloop %}")))
        let loops = try #require(Scoring.score(of: nestedLoops(10, around: "")))
        let loop = try #require(Scoring.score(of: nestedLoops(1, around: "")))
        // Nine more loop objects in the chain, of eight fields and `parentloop` each.
        #expect((deep - loops) - (shallow - loop) == 9 * 9)
        let body = String(repeating: "{% assign x = forloop %}", count: 20)
        expectStopsAtTheScore(
            nestedLoops(99, around: "{% for z in (1..1000000) %}\(body){% endfor %}"),
            in: Rendering.environment(limits: Self.tenthOfTheScore))
    }

    /// An array filter visits every element: `compact` over 1,000 objects scored 5 points.
    @Test(arguments: ["compact", "compact: 'a'", "map: 'a'", "uniq", "reverse", "sort: 'a'", "sum: 'a'"])
    func arrayFiltersScoreEachElement(filter: String) throws {
        let one = try #require(Scoring.score(of: "{% assign r = list | \(filter) %}", ["list": [["a": 1]]]))
        let objects = LiquidValue.array(Array(repeating: ["a": 1], count: 1_001))
        let many = try #require(Scoring.score(of: "{% assign r = list | \(filter) %}", ["list": objects]))
        #expect(many - one >= 1_000)
    }

    /// A filter that reads more text than the score has left fails the render: `FilterTextReadTests` checks it fails
    /// before it scans the text.
    @Test(arguments: ["split: 'zz'", "replace: 'zz', 'y'", "upcase", "strip_html", "escape"])
    func filtersStopBeforeScanningTextTheScoreCannotPay(filter: String) throws {
        var limits = LiquidLimits.untimed
        limits.maxRenderScore = 2_000
        let text = LiquidValue.string(String(repeating: "x", count: 8 << 20))
        let error = try #require(
            Rendering.error("{% assign r = s | \(filter) %}", ["s": text], in: Rendering.environment(limits: limits)))
        #expect(error.kind == .limitExceeded(.renderScore))
    }

    /// A string read as a number is read no further than its first 128 bytes: a million coercions of a 4 MiB
    /// string took 2 to 13 ms each in a release build.
    @Test(arguments: [
        "{% assign r = s | plus: 1 %}", "{% assign r = 1 | times: s %}", "{% assign r = 'abc' | truncate: s %}",
        "{% assign r = 'a b' | truncatewords: s %}", "{% assign r = 1.5 | round: s %}",
        "{% for x in (s..1) %}{% endfor %}", "{% tablerow x in (1..1) cols: s %}{% endtablerow %}",
    ])
    func numbersAreReadFromTheStartOfAString(template: String) throws {
        // As many coercions as the default limits allow in a release build, which times them; fewer in a debug build.
        let huge = LiquidValue.string("1" + String(repeating: " ", count: 4 << 20))
        let elapsed = try ContinuousClock().measure {
            _ = try Rendering.render("{% for i in (1..\(Self.coercions)) %}\(template){% endfor %}", ["s": huge])
        }
        if LimitTiming.checksDefaultLimitTime {
            #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
        }
    }

    /// A partial's parsed template holds 20 to 30 times its source in memory, so each byte parsed scores a point.
    @Test func eachByteOfPartialSourceScoresAPoint() throws {
        let small = try #require(Scoring.score(of: "{% render 'p' %}", partials: ["p": "{% if false %}x{% endif %}"]))
        let body = "{% if false %}" + String(repeating: "x", count: 4_000) + "{% endif %}"
        let large = try #require(Scoring.score(of: "{% render 'p' %}", partials: ["p": body]))
        #expect(large - small == 3_999)
    }
}
