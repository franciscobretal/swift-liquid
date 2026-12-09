/// An expression followed by a chain of filters, as in `{{ title | upcase | truncate: 20 }}`.
package struct FilteredExpression: Sendable {
    /// The value the first filter receives.
    package let expression: Expression
    /// The filters, applied left to right.
    package let filters: [FilterCall]

    init(expression: Expression, filters: [FilterCall] = []) {
        self.expression = expression
        self.filters = filters
    }
}
