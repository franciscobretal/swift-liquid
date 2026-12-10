import Liquid

/// The vendored liquid-spec file, `{"commit": …, "left_out": […], "cases": […]}`, as `scripts/convert-liquid-spec`
/// writes it, read with its objects' keys in order.
struct LiquidSpecSuite: Sendable {
    /// The liquid-spec commit the file was converted from.
    let commit: String
    /// The suites the conversion left out, with how many cases each has.
    let leftOut: [String: Int]
    let cases: [LiquidSpecCase]

    static func load() throws -> LiquidSpecSuite {
        let root = SuiteValues.dictionary(try ConformanceResources.orderedJSON("liquid_spec"))
        let leftOut: [LiquidValue] = if case .array(let suites) = root["left_out"] { suites } else { [] }
        let cases: [LiquidValue] = if case .array(let cases) = root["cases"] { cases } else { [] }
        return LiquidSpecSuite(
            commit: SuiteValues.string(root["commit"]) ?? "",
            leftOut: Dictionary(leftOut.compactMap(Self.leftOutSuite)) { first, _ in first },
            cases: cases.compactMap(LiquidSpecCase.init))
    }

    private static func leftOutSuite(_ value: LiquidValue) -> (String, Int)? {
        let suite = SuiteValues.dictionary(value)
        guard let name = SuiteValues.string(suite["suite"]), case .int(let count) = suite["cases"] else {
            return nil
        }
        return (name, count)
    }
}
