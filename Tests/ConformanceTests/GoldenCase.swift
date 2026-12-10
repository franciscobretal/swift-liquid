import Liquid

/// One test of the Golden Liquid suite, read from the vendored file: the case it runs as here, and whether it is for
/// the stricter mode this library does not have.
struct GoldenCase: Sendable {
    /// The test as it runs: lax unless tagged `strict`, with its data and partials, at the Unix epoch.
    let conformance: ConformanceCase
    /// Whether the test is tagged `strict2`, a mode Shopify added after 5.10.
    let isStrict2: Bool

    var name: String { conformance.name }

    /// The test `value` describes, or `nil` when it has no name or template.
    init?(_ value: LiquidValue) {
        guard case .object(let test) = value, case .string(let name) = test["name"],
            case .string(let template) = test["template"]
        else {
            return nil
        }
        let tags: [LiquidValue] = if case .array(let tags) = test["tags"] { tags } else { [] }
        conformance = ConformanceCase(
            name: name, template: template, data: SuiteValues.dictionary(test["data"]),
            partials: GoldenPartials(
                sources: SuiteValues.dictionary(test["templates"]).compactMapValues(SuiteValues.string)),
            syntax: tags.contains(.string("strict")) ? .strict : .lax, now: 0,
            expectation: Self.expectation(test))
        isStrict2 = tags.contains(.string("strict2"))
    }

    /// The suite's `result`, or each of its `results` where the output depends on the implementation, or an error
    /// when the test is `invalid`.
    private static func expectation(_ test: LiquidObject) -> ConformanceExpectation {
        guard test["invalid"] != .bool(true) else {
            return .error(ExpectedError())
        }
        return .output(SuiteValues.strings(test["results"]) ?? SuiteValues.string(test["result"]).map { [$0] } ?? [])
    }
}
