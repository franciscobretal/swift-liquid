/// An expression of the syntax tree in any of its forms, as analysis reads it.
enum ExpressionSource: Sendable {
    case expression(Expression)
    case filtered(FilteredExpression)
    case condition(Condition)

    init(_ expression: LiquidExpression) {
        switch expression.storage {
        case .value(let value): self = .filtered(value)
        case .condition(let condition): self = .condition(condition)
        }
    }

    /// The filters applied, in order.
    var filterCalls: [FilterCall] {
        guard case .filtered(let value) = self else {
            return []
        }
        return value.filters
    }

    /// Every variable read, in the order rendering reads them.
    var lookups: [VariableLookup] {
        var lookups: [VariableLookup] = []
        switch self {
        case .expression(let expression):
            expression.appendLookups(to: &lookups)
        case .filtered(let value):
            value.expression.appendLookups(to: &lookups)
            for filter in value.filters {
                filter.positional.forEach { $0.appendLookups(to: &lookups) }
                filter.keyword.forEach { $0.value.appendLookups(to: &lookups) }
            }
        case .condition(let condition):
            for comparison in [condition.first] + condition.rest.map(\.comparison) {
                comparison.appendLookups(to: &lookups)
            }
        }
        return lookups
    }

    /// The public description of the expression.
    var summary: ExpressionSummary {
        ExpressionSummary(kind: kind, filters: filterCalls.map(\.filter.name), variables: lookups)
    }

    private var kind: ExpressionSummary.Kind {
        switch self {
        case .expression(let expression): expression.summaryKind
        case .filtered(let value): value.expression.summaryKind
        case .condition: .condition
        }
    }
}
