/// Why a liquid-spec case is not run: each category of case that cannot run here, in the order a case is put in
/// one. The Shopify Compatibility article lists them with their counts.
///
/// A category is decided by what the case needs, not by how liquid-spec tags it: a case tagged as needing Ruby's
/// types or objects runs when its data is plain JSON and every test object it names is one of liquid-spec's
/// standard, portable ones.
enum LiquidSpecExclusion: String, CaseIterable, Sendable {
    case inlineErrors = "renders errors inline"
    case strict2 = "needs strict2"
    case platformSpecific = "platform-specific"
    case rubyObjects = "Ruby test objects"
    case binaryData = "invalid UTF-8"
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
        case .rubyObjects: ["template_factory"]
        case .binaryData: ["binary_data"]
        case .unportableData: []
        }
    }

    /// The features of cases that run unless their data puts them in a category: the standard test objects, which
    /// have Swift versions here, values fixed by the conversion, the parse modes, which choose how a case runs rather
    /// than whether it does, and the tags liquid-spec gives cases about Ruby's types and objects, or about behaviour
    /// its own adapter for Shopify's library leaves out, which are decided by the data.
    static let runnableFeatures: Set<String> = [
        "core", "drops", "randomness", "lax_parsing", "strict_parsing", "strict2_parsing", "ruby_types", "ruby_drops",
        "drop_class_output", "self_environment_shadowing", "range_resource_limits",
    ]

    /// The first category `test` falls in, or `nil` when it runs.
    static func of(_ test: LiquidSpecCase) -> LiquidSpecExclusion? {
        allCases.first { $0.excludes(test) }
    }

    private func excludes(_ test: LiquidSpecCase) -> Bool {
        switch self {
        case .inlineErrors: test.rendersErrorsInline || !test.features.isDisjoint(with: features)
        case .strict2: test.syntaxModes.isEmpty || !test.features.isDisjoint(with: features)
        case .rubyObjects:
            !LiquidSpecObjects.rubyOnlyNames(in: test.environment).isEmpty || !test.features.isDisjoint(with: features)
        case .unportableData: test.unportable != nil
        default: !test.features.isDisjoint(with: features)
        }
    }
}
