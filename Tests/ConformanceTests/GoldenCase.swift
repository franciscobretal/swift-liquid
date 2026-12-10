import Liquid

/// One test of the Golden Liquid suite: a template, the data and partials it renders with, and what Shopify gives.
struct GoldenCase: Sendable {
    let name: String
    let template: String
    /// The globals the template renders with. Objects nested in them keep the suite's key order, as Ruby's hashes do.
    let data: [String: LiquidValue]
    /// The partials `render` and `include` may name, by name.
    let partials: [String: String]
    /// The outputs Shopify may give: the suite's `result`, or each of its `results` where the output depends on the
    /// implementation; empty when Shopify raises an error.
    let results: [String]
    /// Whether Shopify raises an error, when parsing or when rendering.
    let expectsError: Bool
    let isStrict: Bool
    let isStrict2: Bool

    /// The test `value` describes, or `nil` when it has no name or template.
    init?(_ value: LiquidValue) {
        guard case .object(let test) = value, case .string(let name) = test["name"],
            case .string(let template) = test["template"]
        else {
            return nil
        }
        self.name = name
        self.template = template
        data = Self.dictionary(test["data"])
        partials = Self.dictionary(test["templates"]).compactMapValues(Self.string)
        results = Self.strings(test["results"]) ?? Self.string(test["result"]).map { [$0] } ?? []
        expectsError = test["invalid"] == .bool(true)
        let tags: [LiquidValue] = if case .array(let tags) = test["tags"] { tags } else { [] }
        isStrict = tags.contains(.string("strict"))
        isStrict2 = tags.contains(.string("strict2"))
    }

    private static func dictionary(_ value: LiquidValue?) -> [String: LiquidValue] {
        guard case .object(let object) = value else {
            return [:]
        }
        return Dictionary(object.map { ($0.key, $0.value) }) { first, _ in first }
    }

    private static func strings(_ value: LiquidValue?) -> [String]? {
        guard case .array(let elements) = value else {
            return nil
        }
        return elements.compactMap(string)
    }

    private static func string(_ value: LiquidValue?) -> String? {
        guard case .string(let string) = value else {
            return nil
        }
        return string
    }
}
