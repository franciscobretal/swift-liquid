import Liquid
import LiquidTestSupport
import Testing

/// Random decimals, most of them of the shapes the standard library's parser traps on, are read without a crash and
/// to the same `Double` wherever they are written: in a JSON document, as a number literal and in a string a filter
/// reads.
@Suite("Decimal fuzzing")
struct DecimalFuzzTests {
    private static let seed: UInt64 = 0xDEC1_F022

    /// How many digits a number has before and after its point. The first of each group is the shape that traps.
    private static let shapes = [(44, 14), (150, 14), (15, 14), (89, 69), (37, 69), (23, 83), (98, 152), (300, 331)]

    private static func digits(_ count: Int, _ generator: inout SplitMix64) -> String {
        String((0..<count).map { _ in Character(Unicode.Scalar(UInt8(ascii: "0") + UInt8(generator.next() % 10))) })
    }

    /// `whole.fraction` with a leading 9, which fills the standard library's division, or any digit but zero.
    private static func decimal(_ shape: (whole: Int, fraction: Int), _ generator: inout SplitMix64) -> String {
        let first = generator.next() % 4 == 0 ? String(1 + generator.next() % 9) : "9"
        return first + digits(shape.whole - 1, &generator) + "." + digits(shape.fraction, &generator)
    }

    private func double(_ value: LiquidValue) -> Double? {
        guard case .double(let double) = value else {
            return nil
        }
        return double
    }

    @Test func decimalsReadTheSameInJSONLiteralsAndFilters() throws {
        var generator = SplitMix64(seed: Self.seed)
        let environment = Environment(limits: .untimed, outputEscaping: .none)
        for round in 0..<600 {
            let text = Self.decimal(Self.shapes[round % Self.shapes.count], &generator)
            let read = try #require(double(try LiquidValue(json: text)), "\(text)")
            #expect(read.isFinite && read > 0, "\(text)")
            #expect(try LiquidValue(json: "-\(text)") == .double(-read), "\(text)")
            let written = try environment.parse("{{ n }}").render(["n": .double(read)])
            #expect(try environment.parse("{{ \(text) }}").render() == written, "\(text)")
            guard text.utf8.count <= 128 else {
                continue
            }
            #expect(try environment.parse("{{ '\(text)' | plus: 0 }}").render() == written, "\(text)")
            #expect(try environment.parse("{{ t | abs }}").render(["t": .string("-" + text)]) == written, "\(text)")
        }
    }

    /// The digits a double is printed with read back as that double, through the JSON reader and a literal.
    @Test func printedDoublesReadBack() throws {
        var generator = SplitMix64(seed: Self.seed + 1)
        let environment = Environment(limits: .untimed, outputEscaping: .none)
        for _ in 0..<2_000 {
            let value = Double(bitPattern: generator.next())
            guard value.isFinite else {
                continue
            }
            #expect(try LiquidValue(json: "[\(value)]") == [.double(value)], "\(value)")
            // A price or the like, which is printed without an exponent.
            let plain = Double(generator.next() % 1_000_000_000_000_000) / 1_000
            #expect(try environment.parse("{{ \(plain) }}").render() == "\(plain)", "\(plain)")
        }
    }
}
