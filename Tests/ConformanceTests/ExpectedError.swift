/// The error Shopify raises for a conformance case, as far as the suite describes it.
struct ExpectedError: Sendable, Equatable {
    /// The stage Shopify raises it at, when the suite says; either stage passes when it does not.
    var stage: FailureStage?
    /// The line Shopify reports, when the suite gives one.
    var line: Int?
    /// Fragments of Shopify's message, lowercased. Their wording is Ruby's and is not compared, except to tell
    /// Shopify's nesting error from another.
    var messages: [String]

    init(stage: FailureStage? = nil, line: Int? = nil, messages: [String] = []) {
        self.stage = stage
        self.line = line
        self.messages = messages.map { $0.lowercased() }
    }

    /// Whether Shopify raises `Nesting too deep`, the error that the parse and partial depth limits stand for here.
    var isNestingTooDeep: Bool {
        messages.contains { $0.contains("nesting too deep") }
    }
}
