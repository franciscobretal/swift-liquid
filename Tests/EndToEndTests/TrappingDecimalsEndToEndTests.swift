import Liquid
import LiquidTestSupport
import Testing

/// Decimal numbers that the standard library's parser traps on are read wherever a template or its data may write
/// one: a JSON document, a number literal and a string a filter reads as a number. Through the public API only.
@Suite("Trapping decimals end to end")
struct TrappingDecimalsEndToEndTests {
    private static let numbers = [
        (TrappingDecimals.long, "9.223388888888888e+149"), (TrappingDecimals.short, "9.192734055824028e+43"),
    ]

    private func render(
        _ source: String, _ globals: [String: LiquidValue] = [:], mode: SyntaxMode = .strict
    ) throws -> String {
        try Environment(syntax: mode, outputEscaping: .none).parse(source).render(globals)
    }

    @Test func jsonDocumentsHoldThem() throws {
        #expect(try LiquidValue(json: TrappingDecimals.long) == .double(TrappingDecimals.longValue))
        #expect(try LiquidValue(json: "-" + TrappingDecimals.long) == .double(-TrappingDecimals.longValue))
        #expect(try LiquidValue(json: TrappingDecimals.short) == .double(TrappingDecimals.shortValue))
        let document = #"{"prices": [\#(TrappingDecimals.long), -\#(TrappingDecimals.short), 1.5]}"#
        let data = try LiquidValue(json: Array(document.utf8))
        #expect(
            try render("{{ data.prices | join: ' ' }}", ["data": data])
                == "9.223388888888888e+149 -9.192734055824028e+43 1.5")
    }

    /// The JSON reader moves the point before it reads the digits, and an exponent moves it again.
    @Test func jsonNumbersWithAnExponentHoldThem() throws {
        let digits = TrappingDecimals.long.filter { $0 != "." }
        #expect(try LiquidValue(json: "\(digits)e-14") == .double(TrappingDecimals.longValue))
        #expect(try LiquidValue(json: "0.\(digits)E150") == .double(TrappingDecimals.longValue))
        #expect(try LiquidValue(json: "0.\(digits.prefix(163))1e150") == .double(TrappingDecimals.longValue))
        #expect(try LiquidValue(json: "\(TrappingDecimals.short)e-44") == .double(0.9192734055824029))
    }

    @Test(arguments: [SyntaxMode.strict, .warn, .lax])
    func numberLiteralsWriteThem(mode: SyntaxMode) throws {
        for (number, output) in Self.numbers {
            #expect(try render("{{ \(number) }}", mode: mode) == output)
            #expect(try render("{{ -\(number) }}", mode: mode) == "-" + output)
            #expect(try render("{% if \(number) > 1 %}more{% endif %}", mode: mode) == "more")
            #expect(try render("{% assign n = \(number) %}{{ n | divided_by: 2 | times: 2 }}", mode: mode) == output)
        }
    }

    @Test func filtersReadThemFromStrings() throws {
        let short = TrappingDecimals.short
        #expect(short.utf8.count <= 128)
        #expect(try render("{{ '\(short)' | plus: 0 }}") == "9.192734055824028e+43")
        #expect(try render("{{ '-\(short)' | abs }}") == "9.192734055824028e+43")
        #expect(try render("{{ 1 | minus: text }}", ["text": .string(short)]) == "-9.192734055824028e+43")
        #expect(
            try render("{{ text | times: 1 | at_least: 0 }}", ["text": .string("  \(short)\n")])
                == "9.192734055824028e+43")
        #expect(try render("{{ text | floor }}", ["text": .string("0.\(short.filter { $0 != "." })")]) == "0")
    }
}
