/// How the standard filters read values as text, on top of the shared value semantics: Shopify's `Utils.to_s`,
/// which writes a scalar as `{{ }}` does but an array or a hash as Ruby inspects it.
enum FilterValues {
    /// Shopify's `Utils.to_s`: strings as they are, `nil` as nothing, numbers as Ruby prints them, arrays and objects
    /// as Ruby inspects them. Built within the limit of `run`.
    static func text(_ value: LiquidValue, _ run: FilterRun) throws -> String {
        guard isCollection(value) else {
            try chargeFloat(value, run.budget)
            return value.outputText
        }
        var builder = run.textBuilder()
        try appendText(value, to: &builder)
        return builder.string
    }

    /// Scores writing `value` as text when it is a float, at ``RubyFloat/writingPoints``.
    private static func chargeFloat(_ value: LiquidValue, _ budget: WorkBudget) throws {
        guard case .double = value.resolvedForOutput else {
            return
        }
        try budget.step(reading: RubyFloat.writingPoints * LiquidValue.textBytesPerPoint)
    }

    /// Appends the text of `value`, as ``text(_:_:)`` gives it, to `builder`.
    ///
    /// Inspecting a collection writes its text a character at a time, several times slower than copying text, so it
    /// is charged to the call's budget at ``LiquidValue/inspectionCost(_:)``, and a point for every value it visits.
    static func appendText(_ value: LiquidValue, to builder: inout FilterTextBuilder) throws {
        guard isCollection(value) else {
            try chargeFloat(value, builder.run.budget)
            try builder.append(value.outputText)
            return
        }
        let budget = builder.run.budget
        let start = builder.bytes.count
        try traversing {
            try RubyInspection.write(value, visit: { try budget.step(reading: LiquidValue.textBytesPerPoint) }) {
                try builder.append($0)
            }
        }
        budget.record(LiquidValue.inspectionCost(builder.bytes.count - start) * LiquidValue.textBytesPerPoint)
    }

    /// The result of `body`, a walk over values, with a walk that had to stop (a value nested too deep) reported as
    /// the filter's render error.
    static func traversing<Result>(_ body: () throws -> Result) throws -> Result {
        do {
            return try body()
        } catch let failure as ValueTraversalFailure {
            throw FilterError.render(failure.message)
        }
    }

    /// The longest text of a value an error message quotes, in UTF-8 bytes.
    static let maxQuotedBytes = 200

    /// The text of `value` for an error message: a scalar cut to ``maxQuotedBytes`` at a character boundary with
    /// `…` after it, and an array or an object whose text would be longer written as `…` alone.
    static func plainText(_ value: LiquidValue) -> String {
        guard isCollection(value) else {
            return cut(value.outputText)
        }
        let run = FilterRun(
            name: "", arguments: [], context: FilterContext(limits: LiquidLimits(maxAssignBytes: maxQuotedBytes)))
        return (try? text(value, run)) ?? "…"
    }

    private static func cut(_ text: String) -> String {
        guard text.utf8.count > maxQuotedBytes else {
            return text
        }
        var end = text.utf8.index(text.utf8.startIndex, offsetBy: maxQuotedBytes)
        while ASCII.isContinuation(text.utf8[end]) {
            end = text.utf8.index(before: end)
        }
        return String(decoding: text.utf8[..<end], as: UTF8.self) + "…"
    }

    private static func isCollection(_ value: LiquidValue) -> Bool {
        switch value.resolvedForOutput {
        case .array, .object: true
        default: false
        }
    }
}
