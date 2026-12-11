/// Builds the standard filters: each checks its argument count as Shopify does before it runs.
enum FilterBuilder {
    /// The body of a standard filter: its input and the call.
    typealias Body = @Sendable (_ input: LiquidValue, _ run: FilterRun) throws -> LiquidValue

    /// A filter named `name` taking `required` arguments and up to `optional` more.
    ///
    /// Keyword arguments reach the filter as one object after the positional ones, as Ruby passes them, so they
    /// count as one more argument. A filter that `readsProperties` of its values, as `map` does, reads variables
    /// through `self`.
    static func make(
        _ name: String, required: Int = 0, optional: Int = 0, readsProperties: Bool = false, _ body: @escaping Body
    ) -> Filter {
        Filter(
            name: name, readsProperties: readsProperties,
            metered: { input, arguments, context, work in
                let values =
                    arguments.keyword.isEmpty
                    ? arguments.positional : arguments.positional + [.object(arguments.keyword)]
                guard values.count >= required, values.count <= required + optional else {
                    throw FilterError.argumentCount(given: values.count, required: required, optional: optional)
                }
                let run = FilterRun(name: name, arguments: values, context: context)
                defer { work = run.budget.spent }
                return try body(input, run)
            })
    }

    /// The same filter under another name, as `h` is `escape`.
    static func alias(_ name: String, of filter: Filter) -> Filter {
        guard let metered = filter.metered else {
            return Filter(name: name, function: filter.function)
        }
        return Filter(name: name, readsProperties: filter.readsProperties, metered: metered)
    }
}
