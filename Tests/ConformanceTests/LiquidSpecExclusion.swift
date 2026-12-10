/// Why a liquid-spec case is not run: each category of case that cannot run here, in the order a case is put in
/// one. The Shopify Compatibility article lists them with their counts.
enum LiquidSpecExclusion: String, CaseIterable, Sendable {
    case inlineErrors = "renders errors inline"
    case strict2 = "needs strict2"
    case platformSpecific = "platform-specific"
    case notInShopifyLiquid = "not Shopify Liquid's behaviour"
    case rubyTypes = "Ruby types"
    case rubyObjects = "Ruby test objects"
    case rubyClassNames = "Ruby class names"
    case binaryData = "invalid UTF-8"
    case templateFactory = "Ruby template factory"
    case unportableData = "data JSON cannot hold"

    /// The liquid-spec features that put a case in this category.
    var features: Set<String> {
        switch self {
        case .inlineErrors: ["inline_errors"]
        case .strict2: ["strict2_blank_body_errors"]
        case .platformSpecific:
            [
                "shopify_tags", "shopify_objects", "shopify_filters", "shopify_includes", "shopify_blank",
                "shopify_error_handling", "shopify_error_format", "shopify_string_access",
                "shopify_resource_limits", "activesupport",
            ]
        case .notInShopifyLiquid: ["self_environment_shadowing", "range_resource_limits"]
        case .rubyTypes: ["ruby_types"]
        case .rubyObjects: ["ruby_drops"]
        case .rubyClassNames: ["drop_class_output"]
        case .binaryData: ["binary_data"]
        case .templateFactory: ["template_factory"]
        case .unportableData: []
        }
    }

    /// The features of cases that run: the standard test objects, which have Swift versions here, values fixed by
    /// the conversion, and the parse modes, which choose how a case runs rather than whether it does.
    static let runnableFeatures: Set<String> = [
        "core", "drops", "randomness", "lax_parsing", "strict_parsing", "strict2_parsing",
    ]

    /// The first category `test` falls in, or `nil` when it runs.
    static func of(_ test: LiquidSpecCase) -> LiquidSpecExclusion? {
        allCases.first { $0.excludes(test) }
    }

    private func excludes(_ test: LiquidSpecCase) -> Bool {
        switch self {
        case .inlineErrors: test.rendersErrorsInline || !test.features.isDisjoint(with: features)
        case .strict2: test.syntaxModes.isEmpty || !test.features.isDisjoint(with: features)
        case .unportableData: test.unportable != nil
        default: !test.features.isDisjoint(with: features)
        }
    }
}
