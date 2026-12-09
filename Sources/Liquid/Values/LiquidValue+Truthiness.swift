extension LiquidValue {
    /// Whether the value counts as true in a condition.
    ///
    /// Only `nil` and `false` are falsy; `0`, `""` and empty collections are truthy, as in Shopify Liquid.
    public var isTruthy: Bool {
        switch self {
        case .null: false
        case .bool(let value): value
        default: true
        }
    }
}
