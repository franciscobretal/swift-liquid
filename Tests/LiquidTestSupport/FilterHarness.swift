import Liquid

/// Calls standard filters through the public API, as the renderer will: by name from an ``Environment``, with
/// evaluated arguments and a ``FilterContext``.
public enum FilterHarness {
    /// The standard filters.
    public static let filters = Environment().filters

    /// The error `name` throws for `input` and `arguments`, or `nil` when it returns.
    public static func error(
        _ name: String, _ input: LiquidValue, _ arguments: [LiquidValue], keyword: LiquidObject = LiquidObject(),
        context: FilterContext = FilterContext()
    ) -> LiquidError? {
        do {
            _ = try apply(name, input, arguments, keyword: keyword, context: context)
            return nil
        } catch let error as LiquidError {
            return error
        } catch {
            return LiquidError(kind: .render, message: "unexpected \(error)", location: nil)
        }
    }

    /// The result of `name` applied to `input` with `arguments` and `keyword`.
    public static func apply(
        _ name: String, _ input: LiquidValue, _ arguments: [LiquidValue], keyword: LiquidObject = LiquidObject(),
        context: FilterContext = FilterContext()
    ) throws -> LiquidValue {
        guard let filter = filters[name] else {
            throw LiquidError(kind: .undefinedFilter, message: "no filter \(name)", location: nil)
        }
        return try filter.function(input, FilterArguments(positional: arguments, keyword: keyword), context)
    }

    /// What one element of an array counts against ``LiquidLimits/maxAssignBytes``.
    public static let elementCost = MemoryLayout<LiquidValue>.stride

    /// A context whose filters may build values of at most `bytes` bytes.
    public static func limited(_ bytes: Int) -> FilterContext {
        FilterContext(limits: LiquidLimits(maxAssignBytes: bytes, maxRenderDuration: nil))
    }
}
