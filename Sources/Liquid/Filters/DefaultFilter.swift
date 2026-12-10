/// The `default` filter: its argument in place of `nil`, `false` and empty strings, arrays and objects.
enum DefaultFilter {
    static let filter = FilterBuilder.make("default", optional: 2) { input, run in
        let fallback = run.argument(0) ?? .string("")
        let allowFalse: Bool
        if case .object(let options) = run.argument(1) {
            allowFalse = options["allow_false"]?.isTruthy ?? false
        } else {
            allowFalse = false
        }
        return isMissing(input, allowFalse: allowFalse) ? fallback : input
    }

    /// Whether `default` replaces `value`. With `allow_false`, `false` is kept.
    static func isMissing(_ value: LiquidValue, allowFalse: Bool) -> Bool {
        switch value.resolvedForOutput {
        case .null: true
        case .bool(let flag): !flag && !allowFalse
        default: value.isLiquidEmpty
        }
    }
}
