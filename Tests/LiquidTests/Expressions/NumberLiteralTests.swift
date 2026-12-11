import LiquidTestSupport
import Testing

@testable import Liquid

@Suite("Number literals")
struct NumberLiteralTests {
    private func parseError(_ source: String, _ mode: SyntaxMode) -> LiquidError? {
        let environment = Environment(
            limits: LiquidLimits(maxSourceBytes: 1 << 20, maxRenderDuration: nil), syntax: mode)
        do {
            _ = try environment.parse(source)
            return nil
        } catch {
            return error as? LiquidError
        }
    }

    private func parse(_ text: String) -> LiquidValue? {
        NumberLiteral.parse(ArraySlice(text.utf8))
    }

    @Test func integersDoublesAndOverflow() {
        #expect(parse("12") == .int(12))
        #expect(parse("-12") == .int(-12))
        #expect(parse("1.25") == .double(1.25))
        #expect(parse("9223372036854775808") == .double(9_223_372_036_854_775_808))
        #expect(parse("-9223372036854775809") == .double(-0x1p63))
    }

    /// Integers too long for an `Int` become doubles however many digits they have, until the value itself is too
    /// large for a finite `Double`.
    @Test func longLiteralsAreReadTheSameAtAnyLength() {
        let zeros = String(repeating: "0", count: 65_536)
        #expect(parse(zeros + "12") == .int(12))
        #expect(parse(zeros + "9223372036854775808") == .double(0x1p63))
        #expect(parse("0." + String(repeating: "1", count: 65_536)) == .double(0.111_111_111_111_111_1))
        #expect(parse("1." + zeros + "1") == .double(1))
        #expect(parse(String(repeating: "9", count: 308)) == .double(1e308))
        #expect(parse("-" + String(repeating: "9", count: 300) + ".5") == .double(-1e300))
        #expect(parse(String(repeating: "9", count: 309)) == nil)
        #expect(parse(String(repeating: "9", count: 310)) == nil)
        #expect(parse(String(repeating: "9", count: 65_536)) == nil)
        #expect(parse(String(repeating: "9", count: 65_536) + ".5") == nil)
    }

    /// The standard library's parser traps on these; a literal is read without it.
    @Test func literalsThatTrapTheStandardLibraryAreRead() {
        #expect(parse(TrappingDecimals.long) == .double(TrappingDecimals.longValue))
        #expect(parse("-" + TrappingDecimals.long) == .double(-TrappingDecimals.longValue))
        #expect(parse(TrappingDecimals.short) == .double(TrappingDecimals.shortValue))
        #expect(parse(TrappingDecimals.long.filter { $0 != "." }) == .double(9.223388888888889e163))
    }

    @Test func textThatIsNotANumberIsNotRead() {
        for text in ["", "-", ".", "1.", ".5", "1.2.3", "1x", "1.5x", "x", "1e5", "+1"] {
            #expect(parse(text) == nil)
        }
    }

    @Test func zeroKeepsItsSignAsADouble() {
        #expect(parse("-0") == .int(0))
        guard case .double(let zero) = parse("-0.0") else {
            Issue.record("expected a double")
            return
        }
        #expect(zero == 0 && zero.sign == .minus)
    }

    @Test(arguments: [SyntaxMode.strict, .warn, .lax], [309, 400, 65_536])
    func integersBeyondAFiniteDoubleAreSyntaxErrors(mode: SyntaxMode, digits: Int) {
        let number = String(repeating: "9", count: digits)
        let error = parseError("{{ \(number) }}", mode)
        #expect(error?.kind == .syntax)
        #expect(error?.message == "Invalid number '\(number)'")
        #expect(error?.location?.column == 4)
    }

    @Test func notIntegers() {
        #expect(NumberLiteral.integer(ArraySlice("-".utf8)) == nil)
        #expect(NumberLiteral.integer(ArraySlice("1x".utf8)) == nil)
        #expect(NumberLiteral.integer(ArraySlice("".utf8)) == nil)
    }

    @Test func codingKeysTakeIntegers() {
        let key = LiquidCodingKey(intValue: 3)
        #expect(key.stringValue == "3")
        #expect(key.intValue == 3)
        #expect(LiquidCodingKey(stringValue: "k").intValue == nil)
    }
}
