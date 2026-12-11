extension Expression {
    /// Appends every variable the expression reads: each lookup, then the variables of its computed keys. The
    /// recursion follows the expression's nesting, which the parser bounds by ``LiquidLimits/maxParseDepth``.
    func appendLookups(to lookups: inout [VariableLookup]) {
        switch self {
        case .literal, .empty, .blank:
            return
        case .range(let lower, let upper):
            lower.appendLookups(to: &lookups)
            upper.appendLookups(to: &lookups)
        case .path(let path):
            lookups.append(path.lookup)
            for case .expression(let key) in [path.root] + path.lookups {
                key.appendLookups(to: &lookups)
            }
        }
    }

    var summaryKind: ExpressionSummary.Kind {
        switch self {
        case .literal(let value): .literal(value)
        case .empty: .empty
        case .blank: .blank
        case .range(let lower, let upper):
            .range(lower: ExpressionSource.expression(lower).summary, upper: ExpressionSource.expression(upper).summary)
        case .path(let path): .variable(path.lookup)
        }
    }
}

extension VariablePath {
    /// The path as analysis reports it.
    var lookup: VariableLookup {
        VariableLookup(([root] + lookups).map(\.component))
    }
}

extension PathSegment {
    fileprivate var component: PathComponent {
        switch self {
        case .key(let key), .command(let key): .key(key.text)
        case .index(let index): .index(index)
        case .expression: .dynamic
        }
    }
}

extension Comparison {
    func appendLookups(to lookups: inout [VariableLookup]) {
        switch self {
        case .value(let value):
            value.appendLookups(to: &lookups)
        case .binary(let left, _, let right):
            left.appendLookups(to: &lookups)
            right.appendLookups(to: &lookups)
        }
    }
}
