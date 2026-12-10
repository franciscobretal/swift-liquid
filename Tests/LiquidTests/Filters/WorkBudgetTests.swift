import Liquid
import LiquidTestSupport
import Testing

/// Arrays of many references to one large value cost little against the limit, so the work filters do per element
/// is charged to a per-call budget of ``LiquidLimits/maxAssignBytes``.
@Suite("Filter work budget")
struct WorkBudgetTests {
    private let megabyte = String(repeating: "a", count: 1 << 20)

    private func references(_ count: Int, _ value: LiquidValue) -> LiquidValue {
        .array(Array(repeating: value, count: count))
    }

    @Test(arguments: ["sort", "sort_natural", "uniq", "sum"])
    func readingSharedStringsIsCharged(name: String) {
        #expect(failure(name, references(16, .string(megabyte)), [])?.kind == .limitExceeded(.assignBytes))
        let objects = references(16, ["title": .string(megabyte)])
        #expect(failure(name, objects, ["title"])?.kind == .limitExceeded(.assignBytes))
        #expect(failure(name, references(4, .string(megabyte)), []) == nil)
    }

    @Test func selectingBySharedStringsIsCharged() {
        let objects = references(16, ["title": .string(megabyte)])
        for name in ["where", "reject", "find", "find_index", "has"] {
            #expect(failure(name, objects, ["title", "b"])?.kind == .limitExceeded(.assignBytes), "\(name)")
            #expect(failure(name, objects, ["title"]) == nil, "\(name) without a value reads nothing")
        }
        #expect(failure("map", references(16, .string(megabyte)), ["zz"])?.kind == .limitExceeded(.assignBytes))
        #expect(failure("where", references(16, .string(megabyte)), ["zz"])?.kind == .limitExceeded(.assignBytes))
    }

    @Test func smallWorkIsNotCharged() throws {
        let shared = references(10_000, .string(megabyte))
        #expect(try apply("map", shared, [0]) == references(10_000, "a"))
        #expect(try apply("map", shared, [-1]) == references(10_000, "a"))
        #expect(try apply("first", shared, []) == .string(megabyte))
        let titles: LiquidValue = .array((0..<1000).map { ["title": .string("product \($0)")] })
        #expect(try apply("sort", titles, ["title"]) != .null)
        #expect(try apply("uniq", titles, ["title"]) == titles)
    }

    @Test func indexingWalksToTheCharacter() throws {
        #expect(try apply("map", ["héllo"], [1]) == ["é"])
        #expect(try apply("map", ["héllo"], [-4]) == ["é"])
        #expect(try apply("map", ["héllo"], [5]) == [.null])
        #expect(try apply("map", ["héllo"], [-6]) == [.null])
        #expect(try apply("map", ["héllo"], [.int(Int.min)]) == [.null])
        #expect(try apply("map", ["héllo"], [.int(Int.max)]) == [.null])
        #expect(try apply("map", [""], [0]) == [.null])
    }

    @Test func nestedSharedArraysAreChargedByTheirNodes() {
        var value: LiquidValue = 1
        for _ in 0..<40 {
            value = [value, value]
        }
        let context = FilterHarness.limited(1 << 16)
        #expect(failure("uniq", [value, value], [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("sort", [value, value], [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("where", [["k": value]], ["k", 1], context: context)?.kind == .limitExceeded(.assignBytes))
    }

    @Test func caseInsensitiveSortingHandlesLongKeys() throws {
        let long = String(repeating: "a", count: 1 << 14)
        let keys: LiquidValue = .array((0..<4).map { .string(long + "\($0)") })
        #expect(try apply("sort_natural", keys, []) == keys)
        #expect(try apply("sort_natural", ["b", "A", "a", "B"], []) == ["A", "a", "b", "B"])
    }

    @Test func uniqTreatsEveryNaNAsOne() throws {
        let nans = LiquidValue.array(Array(repeating: .double(.nan), count: 50_000))
        let unique = try apply("uniq", nans, [])
        guard case .array(let kept) = unique else {
            Issue.record("uniq returned \(unique)")
            return
        }
        #expect(kept.count == 1)
    }

    @Test func aDropKeyThatHoldsACycleIsBounded() {
        let cycle = SelfReferencingDrop()
        let property: LiquidValue = ["k": .drop(AnyLiquidDrop(cycle))]
        let drops = LiquidValue.array(Array(repeating: .drop(AnyLiquidDrop(cycle)), count: 2))
        let error = failure("map", drops, [property], context: FilterHarness.limited(1 << 16))
        #expect(error?.kind == .limitExceeded(.assignBytes) || error?.kind == .render)
    }

    @Test func aTemplateCannotMultiplyWorkWithConcat() throws {
        var source = "{% assign a = big | split: '§' %}"
        for _ in 0..<14 {
            source += "{% assign a = a | concat: a %}"
        }
        source += "{{ a | sort | size }}"
        let error = Rendering.error(source, ["big": .string(megabyte)])
        #expect(error?.kind == .limitExceeded(.assignBytes))
    }

    /// What filters read is charged to the render's score, so a loop that calls a filter on a large value over and
    /// over stops at ``LiquidLimits/maxRenderScore`` rather than running for hours.
    @Test(arguments: [
        "uniq", "sort", "sort_natural", "sum", "where: 'size'", "map: 'size'", "uniq: 'size'", "remove: 'x'",
    ])
    func readingInALoopIsChargedToTheScore(filter: String) throws {
        let source = """
            {% assign s = 'x' %}{% for i in (1..16) %}{% assign s = s | append: s %}{% endfor %}\
            {% assign a = s | split: '|' %}{% assign a = a | concat: a | concat: a %}\
            {% for i in (1..1000) %}{{ a | \(filter) | size }}{% endfor %}
            """
        let limits = LiquidLimits(maxRenderScore: 200_000, maxRenderDuration: nil)
        let error = try #require(Rendering.error(source, in: Environment(limits: limits)))
        #expect(error.kind == .limitExceeded(.renderScore))
        let once = source.replacingOccurrences(of: "(1..1000)", with: "(1..2)")
        _ = try Rendering.render(once, in: Environment(limits: limits))
    }

    @Test func aHostFilterIsChargedForWhatItReturnsOnly() throws {
        let length = Filter(name: "length") { input, _ in
            guard case .string(let text) = input else {
                return 0
            }
            return .int(text.utf8.count)
        }
        let environment = Environment(
            limits: LiquidLimits(maxRenderScore: 20_000, maxRenderDuration: nil), filters: [length])
        let globals: [String: LiquidValue] = ["s": .string(String(repeating: "x", count: 1 << 16))]
        let template = try environment.parse("{% for i in (1..100) %}{{ s | length }}{% endfor %}")
        #expect(try template.render(globals).count == 500)
        let standard = try environment.parse("{% for i in (1..100) %}{{ s | remove: 'y' | size }}{% endfor %}")
        #expect(throws: LiquidError.self) { try standard.render(globals) }
    }

    /// A drop whose stand-in holds two references to itself is expanded once, and every value put aside to read is
    /// charged, so reading it neither repeats nor grows its stack past the budget.
    @Test func aDropThatStandsForItselfTwiceIsReadOnce() throws {
        let drop = LiquidValue.drop(AnyLiquidDrop(DoublingDrop()))
        for name in ["sort", "uniq", "sum", "sort_natural"] {
            let error = failure(name, [drop, drop], [])
            #expect(error?.kind != .limitExceeded(.assignBytes), "\(name): \(String(describing: error))")
        }
        #expect(failure("sum", [["a": drop]], ["a"]) == nil)
        #expect(failure("uniq", [drop, drop], [])?.message == "The value nests more than 64 levels")
    }

    @Test func readingValuesNestedTooDeepFails() {
        var deep: LiquidValue = "x"
        for _ in 0..<100 {
            deep = ["k": deep]
        }
        #expect(failure("uniq", [deep], [])?.message == "The value nests more than 64 levels")
        var shallow: LiquidValue = "x"
        for _ in 0..<60 {
            shallow = ["k": shallow]
        }
        #expect(failure("uniq", [shallow], []) == nil)
    }

    @Test func exhaustingTheBudgetSaysWhatWasRead() {
        let error = failure("sort", references(16, .string(megabyte)), [])
        #expect(error?.message == "'sort' read more than the limit of 8388608 bytes from its values")
    }

    /// Collection filters flatten nested arrays first. An array of 32,000 references to one array of 32,000 empty
    /// arrays flattens to nothing, but walking it once took 8 s in a release build; each nested array entered is now
    /// charged, so the walk stops at the budget.
    @Test(arguments: ["sort", "sort_natural", "uniq", "compact", "join", "map", "where", "concat", "reverse", "sum"])
    func flatteningSharedNestedArraysIsCharged(name: String) {
        let empties = references(32_000, references(32_000, []))
        let clock = ContinuousClock()
        var error: LiquidError?
        let arguments: [LiquidValue] = ["concat": [[]], "map": ["a"], "where": ["a"], "join": ["a"]][name] ?? []
        let elapsed = clock.measure { error = failure(name, empties, arguments) }
        #expect(error?.kind == .limitExceeded(.assignBytes))
        #expect(elapsed < .seconds(LimitTiming.budget))
        #expect(failure(name, references(1_000, references(10, [])), arguments) == nil)
    }
}

/// A drop whose `toLiquid` holds two references to itself.
final class SelfReferencingDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }
    func toLiquid() -> LiquidValue? { [.drop(AnyLiquidDrop(self)), .drop(AnyLiquidDrop(self))] }
}

/// A drop that stands for two references to itself, so expanding it naively doubles at every level.
final class DoublingDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? {
        let me = LiquidValue.drop(AnyLiquidDrop(self))
        return [me, me]
    }
}
