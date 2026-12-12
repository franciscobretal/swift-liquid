import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Every limit at its default value, met and passed by one, and templates and data built to multiply work past them.
/// Each adversarial case must fail with the documented error, at a location, within ``LimitTiming/budget``.
@Suite("Limit torture")
struct LimitTortureTests {
    private static let mebibyte = 1 << 20

    /// The error `body` throws, after checking it took less than the timing budget.
    private func timedError(
        within budget: Double = LimitTiming.budget, sourceLocation: SourceLocation = #_sourceLocation,
        _ body: () throws -> Void
    ) -> LiquidError? {
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure {
            error = thrownLiquidError(sourceLocation: sourceLocation) { try body() }
        }
        if LimitTiming.checksDefaultLimitTime {
            #expect(elapsed < .seconds(budget), "took \(elapsed)", sourceLocation: sourceLocation)
        }
        return error
    }

    private func timedRenderError(
        _ source: String, _ globals: [String: LiquidValue] = [:], in environment: Environment = Rendering.environment(),
        within budget: Double = LimitTiming.budget, sourceLocation: SourceLocation = #_sourceLocation
    ) -> LiquidError? {
        timedError(within: budget, sourceLocation: sourceLocation) {
            _ = try Rendering.render(source, globals, in: environment)
        }
    }

    // MARK: Each default, met and passed by one

    @Test func defaultLoopIterations() throws {
        let limit = LiquidLimits.default.maxLoopIterations
        #expect(try Rendering.render("{% for i in (1..\(limit)) %}{% endfor %}") == "")
        let error = try #require(timedRenderError("\n{% for i in (1..\(limit + 1)) %}{% endfor %}"))
        #expect(error.kind == .limitExceeded(.loopIterations))
        #expect(error.location?.line == 2)
    }

    @Test func defaultOutputBytes() throws {
        let limit = LiquidLimits.default.maxOutputBytes
        let exact = LiquidValue.string(String(repeating: "x", count: limit))
        #expect(try Rendering.render("{{ s }}", ["s": exact]).utf8.count == limit)
        let error = try #require(timedRenderError("{{ s }}!", ["s": exact]))
        #expect(error.kind == .limitExceeded(.outputBytes))
        #expect(error.location?.column == 8)
    }

    @Test func defaultAssignBytes() throws {
        let limit = LiquidLimits.default.maxAssignBytes
        let half = LiquidValue.string(String(repeating: "x", count: limit / 2))
        #expect(try Rendering.render("{% assign a = s | append: s %}{{ a | size }}", ["s": half]) == "\(limit)")
        let source = "{% assign a = s | append: s %}\n{% assign b = '!' %}"
        let error = try #require(timedRenderError(source, ["s": half]))
        #expect(error.kind == .limitExceeded(.assignBytes))
        #expect(error.location?.line == 2)
    }

    @Test func defaultPartialDepth() throws {
        let limit = LiquidLimits.default.maxPartialDepth
        var partials = (0..<limit).reduce(into: [:]) { $0["p\($1)"] = "{% render 'p\($1 + 1)' %}" }
        partials["p\(limit - 1)"] = "end"
        let environment = Rendering.environment(partials: partials)
        #expect(try Rendering.render("{% render 'p0' %}", in: environment) == "end")
        partials["p\(limit - 1)"] = "{% render 'p\(limit)' %}"
        partials["p\(limit)"] = "end"
        let error = try #require(timedRenderError("{% render 'p0' %}", in: Rendering.environment(partials: partials)))
        #expect(error.kind == .limitExceeded(.partialDepth))
        #expect(error.location?.templateName == "p\(limit - 1)")
    }

    /// A node that scores one point.
    private static let onePoint = "{% if true %}{% endif %}"
    /// The points comparing two strings of 32,000 bytes in an `if` scores: one per 32 bytes, and 3 for the loop
    /// iteration, the `if` and the comparison. Comparing text is the cheapest work per point, so the template that
    /// spends exactly the default score renders in about a second even in a debug build.
    private static let pointsPerComparison = 1_003

    @Test func renderScoreMetAndPassedByOne() throws {
        let limit = LiquidLimits.default.maxRenderScore
        let comparisons = limit / Self.pointsPerComparison
        // The loop itself scores a point; nodes of one point each make up the rest of the limit.
        let padding = String(repeating: Self.onePoint, count: limit - comparisons * Self.pointsPerComparison - 1)
        let loop = "{% for i in (1..\(comparisons)) %}{% if s == t %}{% endif %}{% endfor %}"
        // Two strings with the same bytes, built apart, so that each comparison reads them all.
        let globals: [String: LiquidValue] = [
            "s": .string(String(repeating: "x", count: 32_000)), "t": .string(String(repeating: "x", count: 32_000)),
        ]
        #expect(throws: Never.self) { try Rendering.render(padding + loop, globals) }
        let passed = Self.onePoint + padding + loop
        let error = try #require(timedRenderError(passed, globals))
        #expect(error.kind == .limitExceeded(.renderScore))
    }

    @Test func defaultSourceBytes() throws {
        let limit = LiquidLimits.default.maxSourceBytes
        #expect(throws: Never.self) { try Environment().parse(String(repeating: "x", count: limit)) }
        let error = try #require(timedError { _ = try Environment().parse(String(repeating: "x", count: limit + 1)) })
        #expect(error.kind == .limitExceeded(.sourceBytes))
    }

    @Test func defaultJSONDepth() throws {
        let depth = LiquidValue.defaultMaxDecodingDepth
        let exact = String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
        #expect(throws: Never.self) { try LiquidValue(json: Data(exact.utf8)) }
        let over = "[" + exact + "]"
        #expect(throws: LiquidJSONError.self) { try LiquidValue(json: Data(over.utf8)) }
        let clock = ContinuousClock()
        let hostile = Data(String(repeating: "[", count: 1_000_000).utf8)
        let elapsed = clock.measure {
            #expect(throws: LiquidJSONError.self) { try LiquidValue(json: hostile) }
        }
        #expect(elapsed < .seconds(LimitTiming.budget))
    }

    @Test func traversalDepthOfValuesInATemplate() throws {
        func nested(_ depth: Int) -> LiquidValue {
            (0..<depth).reduce(LiquidValue.int(1)) { inner, _ in .array([inner]) }
        }
        #expect(try Rendering.render("{{ v }}", ["v": nested(60)]) == "1")
        let error = try #require(timedRenderError("{{ v }}", ["v": nested(1_000)]))
        #expect(error.kind == .render)
        #expect(error.location?.column == 1)
    }

    // MARK: Adversarial templates

    @Test func nestedLoopsThatMultiply() throws {
        let source =
            "{% for a in (1..1000) %}{% for b in (1..1000) %}{% for c in (1..1000) %}{% endfor %}"
            + "{% endfor %}{% endfor %}"
        let error = try #require(timedRenderError(source))
        #expect(error.kind == .limitExceeded(.loopIterations))
        #expect(error.location != nil)
    }

    @Test func recursivePartialFanOut() throws {
        let fanOut = String(repeating: "{% render 'p' %}", count: 10)
        for tag in ["render", "include"] {
            let environment = Rendering.environment(partials: [
                "p": fanOut.replacingOccurrences(of: "render", with: tag)
            ])
            let error = try #require(timedRenderError("{% \(tag) 'p' %}", in: environment))
            #expect(error.kind == .limitExceeded(.partialDepth))
            #expect(error.location?.templateName == "p")
        }
    }

    @Test func captureDoubling() throws {
        let source =
            "{% assign s = 'x' %}{% for i in (1..64) %}{% capture s %}{{ s }}{{ s }}{% endcapture %}{% endfor %}"
        let error = try #require(timedRenderError(source))
        #expect(error.kind == .limitExceeded(.assignBytes))
        #expect(error.location != nil)
    }

    @Test func appendDoubling() throws {
        let source = "{% assign s = 'x' %}{% for i in (1..64) %}{% assign s = s | append: s %}{% endfor %}"
        let error = try #require(timedRenderError(source))
        #expect(error.kind == .limitExceeded(.assignBytes))
        #expect(error.location != nil)
    }

    @Test(arguments: [
        ("{{ s | replace: 'x', big }}", LiquidError.Kind.limitExceeded(.assignBytes)),
        ("{{ s | split: '' | join: big }}", .limitExceeded(.assignBytes)),
        ("{% assign parts = s | split: '' %}{{ parts | join: big }}", .limitExceeded(.assignBytes)),
        ("{{ s | prepend: big | replace: 'x', big }}", .limitExceeded(.assignBytes)),
        ("{% for i in (1..100000) %}{{ big }}{% endfor %}", .limitExceeded(.outputBytes)),
        (
            "{{ s | split: 'x' | size }}{{ big | truncatewords: 1000000 }}{{ s | replace: 'x', big }}",
            .limitExceeded(.assignBytes)
        ),
    ])
    func stringFiltersThatGrowOutput(source: String, kind: LiquidError.Kind) throws {
        let globals: [String: LiquidValue] = [
            "s": .string(String(repeating: "x", count: 100_000)), "big": .string(String(repeating: "y", count: 1_000)),
        ]
        let error = try #require(timedRenderError(source, globals))
        #expect(error.kind == kind, "\(error)")
        #expect(error.location != nil)
    }

    @Test func cyclicAndHugeDrops() throws {
        let cyclic = LiquidValue.drop(AnyLiquidDrop(TortureSelfDrop()))
        let output = try #require(timedRenderError("{{ d }}", ["d": cyclic]))
        #expect(output.kind == .render)
        let huge = LiquidValue.drop(AnyLiquidDrop(TortureHugeDrop()))
        let loop = try #require(timedRenderError("{% for x in d %}{% endfor %}", ["d": huge]))
        #expect(loop.kind == .limitExceeded(.loopIterations))
        let path = String(repeating: ".self", count: 10_000)
        let walk = try #require(timedRenderError("{% for i in (1..1000) %}{{ d\(path) }}{% endfor %}", ["d": cyclic]))
        #expect(walk.kind == .render)
    }

    /// Values in a `cycle` and attributes on a `tablerow`: enough that a render that did not score them would take
    /// seconds, few enough that parsing them does not.
    private static let hugeArgumentCount = 20_000

    @Test func cycleAndTablerowWithHugeArgumentLists() throws {
        let values = (0..<Self.hugeArgumentCount).map { "'v\($0)'" }.joined(separator: ", ")
        let loop = "{% for i in (1..2000000) %}{% cycle VALUES %}{% endfor %}"
        // An unnamed cycle keeps its position under its values, which scores their text on every run.
        let unnamed = try #require(timedRenderError(loop.replacingOccurrences(of: "VALUES", with: values)))
        #expect(unnamed.kind == .limitExceeded(.renderScore))
        #expect(unnamed.location != nil)
        // A named one scores a few points a run, so the loop limit stops it; a lower one keeps the test quick.
        var fewerLoops = LiquidLimits.untimed
        fewerLoops.maxLoopIterations = 100_000
        let named = try #require(
            timedRenderError(
                loop.replacingOccurrences(of: "VALUES", with: "'g': " + values),
                in: Rendering.environment(limits: fewerLoops)))
        #expect(named.kind == .limitExceeded(.loopIterations))
        #expect(named.location != nil)
        let attributes = (0..<Self.hugeArgumentCount).map { "a\($0): 1" }.joined(separator: ", ")
        let source = "{% for i in (1..1000) %}{% tablerow x in (1..1000) \(attributes) %}{% endtablerow %}{% endfor %}"
        let tablerow = try #require(timedRenderError(source))
        #expect(tablerow.kind == .limitExceeded(.outputBytes))
    }

    /// Analysis copied a partial's name into the key of every entry located in it: a partial named by 400,000 bytes
    /// whose one `cycle` reads 20,000 variables took 10.6 s and 6.4 GB to analyse, with no limit reported.
    @Test func analysisOfAPartialWithAHugeName() throws {
        let name = String(repeating: "n", count: 400_000)
        let values = (0..<20_000).map { "v\($0)" }.joined(separator: ",")
        let environment = Rendering.environment(
            limits: LiquidLimits(maxRenderDuration: .milliseconds(50)), partials: [name: "{% cycle \(values) %}"])
        let template = try environment.parse("{% render '\(name)' %}")
        let clock = ContinuousClock()
        var analysis: TemplateAnalysis?
        let elapsed = clock.measure { analysis = template.analyze(followingPartials: true) }
        #expect(elapsed < .milliseconds(50) + .seconds(LimitTiming.budget), "took \(elapsed)")
        let result = try #require(analysis)
        if result.problems.isEmpty {
            #expect(result.globals.count == 20_000)
            #expect(result.globals.allSatisfy { $0.location.templateName == name })
        } else {
            #expect(result.problems.last?.kind == .stopped(.deadline))
        }
    }

    // MARK: Every filter with a million elements

    private static let million = LiquidValue.array((0..<1_000_000).map { .int($0 % 10) })
    private static let millionObjects = LiquidValue.array(
        Array(repeating: ["title": "product", "price": 1], count: 1_000_000))

    @Test(arguments: Environment().filters.keys.sorted())
    func everyFilterWithAMillionElements(name: String) {
        let environment = Rendering.environment()
        let clock = ContinuousClock()
        for (input, arguments) in [
            (Self.million, ""), (Self.million, ": 'v1', 'v2'"), (Self.millionObjects, ": 'title'"),
            (Self.million, ": input"),
        ] {
            let source = "{% assign r = input | \(name)\(arguments) %}{{ r | size }}"
            var thrown: (any Error)?
            let elapsed = clock.measure {
                do {
                    _ = try Rendering.render(source, ["input": input], in: environment)
                } catch {
                    thrown = error
                }
            }
            if LimitTiming.checksDefaultLimitTime {
                #expect(elapsed < .seconds(LimitTiming.textBudget), "'\(name)\(arguments)' took \(elapsed)")
            }
            guard let thrown else {
                continue
            }
            #expect(thrown is LiquidError, "'\(name)\(arguments)' threw \(thrown)")
        }
    }
}
