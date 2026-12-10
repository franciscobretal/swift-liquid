import LiquidTestSupport
import Testing

@testable import Liquid

/// A standard filter reads its input and arguments as text through its call's budget, which checks the score left
/// before the filter scans the text: `split` on a 47 MB string, with 2,000 points to spend, scanned all of it for
/// 1.8 s under the address sanitizer before the render failed.
@Suite("Filter text reads")
struct FilterTextReadTests {
    private static let text = LiquidValue.string(String(repeating: "x", count: 8 << 20))

    private func apply(_ name: String, _ arguments: [LiquidValue], remainingScore: Int) throws -> LiquidValue {
        let filter = try #require(Environment().filters[name]?.metered)
        var context = FilterContext()
        context.allowance = ScoreAllowance(remainingScore: remainingScore)
        var work = 0
        return try filter(Self.text, FilterArguments(positional: arguments), context, &work)
    }

    @Test(
        arguments: [
            ("split", ["zz"]), ("replace", ["zz", "y"]), ("upcase", []), ("strip_html", []), ("escape", []),
        ] as [(String, [LiquidValue])])
    func textPastTheScoreLeftFailsBeforeItIsScanned(name: String, arguments: [LiquidValue]) throws {
        let error = try #require(thrownLiquidError { _ = try apply(name, arguments, remainingScore: 2_000) })
        #expect(error.kind == .limitExceeded(.renderScore))
        #expect(error.message == "'\(name)' read past the render score")
    }

    /// `upcase` scores reading ASCII text and mapping it, a point per 32 bytes each.
    @Test func textTheScoreCanPayForIsRead() throws {
        let upcased = try apply("upcase", [], remainingScore: 2 * (8 << 20) / LiquidValue.textBytesPerPoint)
        #expect(upcased == .string(String(repeating: "X", count: 8 << 20)))
    }
}
