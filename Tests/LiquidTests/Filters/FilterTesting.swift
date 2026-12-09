import Liquid
import LiquidTestSupport

/// `name` applied to `input` with `arguments`, through the environment's standard filters.
func apply(
    _ name: String, _ input: LiquidValue, _ arguments: [LiquidValue], keyword: LiquidObject = LiquidObject(),
    context: FilterContext = FilterContext()
) throws -> LiquidValue {
    try FilterHarness.apply(name, input, arguments, keyword: keyword, context: context)
}

/// The error `name` throws for `input` and `arguments`, or `nil` when it returns.
func failure(
    _ name: String, _ input: LiquidValue, _ arguments: [LiquidValue], keyword: LiquidObject = LiquidObject(),
    context: FilterContext = FilterContext()
) -> LiquidError? {
    FilterHarness.error(name, input, arguments, keyword: keyword, context: context)
}
