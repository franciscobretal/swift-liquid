import Liquid

/// One call of a standard filter, made directly or from a template.
struct FilterCall {
    let name: String
    let input: LiquidValue
    let arguments: [LiquidValue]
    let keyword: LiquidObject

    /// The filter's result for `context`.
    func apply(_ context: FilterContext) -> Outcome<LiquidValue> {
        Outcome {
            guard let filter = FilterHarness.environment.filters[name] else {
                return .null
            }
            return try filter.function(input, FilterArguments(positional: arguments, keyword: keyword), context)
        }
    }

    /// A template making the same call, reading its values from ``globals``.
    var source: String {
        let positional = arguments.indices.map { "a\($0)" }
        let named = keyword.keys.map { "\($0): k" }
        let list = (positional + named).joined(separator: ", ")
        return "{{ input | \(name)\(list.isEmpty ? "" : ": " + list) }}"
    }

    /// The values ``source`` reads.
    var globals: [String: LiquidValue] {
        var globals: [String: LiquidValue] = ["input": input, "k": keyword.values.first ?? .null]
        for (index, argument) in arguments.enumerated() {
            globals["a\(index)"] = argument
        }
        return globals
    }
}
