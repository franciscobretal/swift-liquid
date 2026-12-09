import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Random inputs and arguments to every standard filter never crash, and every value a filter builds stays within
/// `maxAssignBytes` unless the filter throws the limit error.
@Suite("Filter fuzzing")
struct FilterFuzzTests {
    private static let names = FilterHarness.filters.keys.sorted()

    /// What a value costs against `maxAssignBytes` when a filter has built it.
    private static func cost(_ value: LiquidValue) -> Int {
        value.assignCost
    }

    private static func context(_ generator: inout SplitMix64) -> FilterContext {
        let limits = [16, 256, 8 << 20]
        let nows: [Double] = [0, 1_700_000_000.25, -1e9, .nan, 1e20]
        let offsets = [0, 3600, -34_200, 86_400 * 30]
        return FilterContext(
            limits: LiquidLimits(maxAssignBytes: limits[Int(generator.next() % 3)]),
            now: nows[Int(generator.next() % UInt64(nows.count))],
            utcOffset: offsets[Int(generator.next() % UInt64(offsets.count))])
    }

    private static func check(_ name: String, _ generator: inout SplitMix64) {
        let input = RandomValues.value(&generator)
        let arguments = (0..<Int(generator.next() % 4)).map { _ in RandomValues.value(&generator) }
        let keyword: LiquidObject = generator.next() % 8 == 0 ? ["allow_false": RandomValues.value(&generator)] : [:]
        let context = context(&generator)
        do {
            let result = try FilterHarness.apply(name, input, arguments, keyword: keyword, context: context)
            let given = LiquidValue.array([input] + arguments + [.object(keyword)])
            let built = cost(result) <= context.limits.maxAssignBytes || RandomValues.contains(given, result)
            #expect(built, "\(name) returned \(cost(result)) bytes over \(context.limits.maxAssignBytes)")
        } catch let error as LiquidError {
            #expect(error.location == nil)
            #expect(!error.message.isEmpty)
        } catch {
            Issue.record("\(name) threw \(error)")
        }
    }

    /// Every filter with every extreme number as its input and as each of its first two arguments, in contexts at
    /// the extremes of the UTC offset and of `now`. Random calls reach a given combination too rarely to be relied
    /// on: `Int.min` as the input of `date` with a non-empty format once trapped and went unnoticed.
    @Test(arguments: [0, Int.min, Int.max, -86_400 * 7])
    func extremeValuesInEveryPosition(utcOffset: Int) {
        let contexts = [Double.nan, .infinity, 1e20, -1e9].map { FilterContext(now: $0, utcOffset: utcOffset) }
        let extremes = RandomValues.numbers + ["%Y %z %s %j %G %c", "now", "2016-03-14 10:15 +05:30", ""]
        for name in Self.names {
            for (index, input) in extremes.enumerated() {
                let context = contexts[index % contexts.count]
                Self.checkBounded(name, input, [], context)
                for argument in extremes {
                    Self.checkBounded(name, input, [argument], context)
                    Self.checkBounded(name, input, [argument, input], context)
                    Self.checkBounded(name, argument, [input, argument], context)
                }
            }
        }
    }

    private static func checkBounded(
        _ name: String, _ input: LiquidValue, _ arguments: [LiquidValue], _ context: FilterContext
    ) {
        do {
            let result = try FilterHarness.apply(name, input, arguments, context: context)
            let given = LiquidValue.array([input] + arguments)
            #expect(cost(result) <= context.limits.maxAssignBytes || RandomValues.contains(given, result))
        } catch let error as LiquidError {
            #expect(!error.message.isEmpty)
        } catch {
            Issue.record("\(name) threw \(error)")
        }
    }

    @Test(arguments: 0..<8)
    func randomCallsOfEveryFilter(batch: UInt64) {
        var generator = SplitMix64(seed: 0xF1_17E5 &+ batch)
        for _ in 0..<150 {
            for name in Self.names {
                Self.check(name, &generator)
            }
        }
    }

    @Test func randomDateStringsAndFormats() {
        var generator = SplitMix64(seed: 0xDA7E)
        for _ in 0..<4_000 {
            let input = LiquidValue.string(RandomValues.text(&generator) + " " + RandomValues.text(&generator))
            let format = LiquidValue.string(RandomValues.text(&generator))
            let context = Self.context(&generator)
            let result = try? FilterHarness.apply("date", input, [format], context: context)
            #expect(result.map { Self.cost($0) <= max(context.limits.maxAssignBytes, Self.cost(input)) } ?? true)
        }
    }

    private static let chainFilters: [(name: String, arguments: Int)] = [
        ("append", 1), ("prepend", 1), ("join", 1), ("upcase", 0), ("downcase", 0), ("capitalize", 0), ("strip", 0),
        ("escape", 0), ("escape_once", 0), ("newline_to_br", 0), ("replace", 2), ("remove", 1), ("truncate", 1),
        ("slice", 2), ("split", 1), ("first", 0), ("last", 0), ("reverse", 0), ("default", 1), ("url_decode", 0),
        ("strip_html", 0), ("sort", 0), ("uniq", 0), ("concat", 1), ("map", 1), ("compact", 0), ("squish", 0),
    ]

    private static let operands = ["c", "u", "list", "'<'", "'>'", "'&'", "''", "'b'", "'x'", "'<u>'", "'\\n'", "1"]

    private static func chain(_ generator: inout SplitMix64) -> String {
        var source = "{{ " + operands[Int(generator.next() % UInt64(operands.count))]
        for _ in 0..<(1 + Int(generator.next() % 4)) {
            let filter = chainFilters[Int(generator.next() % UInt64(chainFilters.count))]
            let arguments = (0..<filter.arguments).map { _ in operands[Int(generator.next() % UInt64(operands.count))] }
            source += " | " + filter.name + (arguments.isEmpty ? "" : ": " + arguments.joined(separator: ", "))
        }
        return source + " }}"
    }

    /// Under HTML escaping, the only markup a render writes is the template's own (`<b>`, `</b>` from a capture) and
    /// `newline_to_br`'s `<br />`: whatever chain of filters a template applies, no `<` from data or from a
    /// template's string literals comes out unescaped.
    @Test func filterChainsNeverWriteUnescapedMarkup() {
        let environment = Environment(syntax: .lax, outputEscaping: .html)
        var generator = SplitMix64(seed: 0x5AFE)
        let user: LiquidValue = "<u>&\"'</u>\n<u>"
        for _ in 0..<5_000 {
            let source = "{% capture c %}<b>{{ u }}</b>{% endcapture %}" + Self.chain(&generator)
            let globals: [String: LiquidValue] = ["u": user, "list": [user, .safe("<b>"), 1]]
            guard let output = try? environment.parse(source).render(globals, options: RenderOptions(now: 0)) else {
                continue
            }
            var rest = output
            for markup in ["<b>", "</b>", "<B>", "</B>", "<br />"] {
                rest = rest.replacingOccurrences(of: markup, with: "")
            }
            #expect(!rest.contains("<"), "\(source) wrote \(output)")
            #expect(!rest.contains("\"") && !rest.contains("'"), "\(source) wrote \(output)")
            #expect(Self.everyAmpersandStartsAnEntity(rest), "\(source) wrote \(output)")
        }
    }

    /// Whether each `&` in `text` begins one of the entities escaping writes. Case filters may raise their letters
    /// (`&AMP;`), which HTML reads the same.
    private static func everyAmpersandStartsAnEntity(_ text: String) -> Bool {
        let entities = ["&amp;", "&lt;", "&gt;", "&quot;", "&#39;"]
        var rest = Substring(text)
        while let ampersand = rest.firstIndex(of: "&") {
            let tail = rest[ampersand...].lowercased()
            guard entities.contains(where: { tail.hasPrefix($0) }) else {
                return false
            }
            rest = rest[rest.index(after: ampersand)...]
        }
        return true
    }
}
