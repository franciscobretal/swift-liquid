/// The `date` filter: formats a moment with Ruby's strftime directives.
///
/// Dates are computed in UTC and shown at the render's ``FilterContext/utcOffset``, or at the offset a date string
/// names. `"now"` and `"today"` are the render's ``FilterContext/now``, never the system clock. Integers and strings
/// of digits are seconds since 1970-01-01T00:00:00Z; other strings are read by ``DateParser``. Anything that is not
/// a date, and an empty format, return the input unchanged.
enum DateFilters {
    static let all: [Filter] = [date]

    static let date = FilterBuilder.make("date", required: 1) { input, run in
        let format = try run.text(argument: 0)
        guard !format.isEmpty, let date = moment(input, run.context) else {
            return input
        }
        return .string(try Strftime.format(date, format, run))
    }

    /// The moment `value` stands for, or `nil` when it is not a date.
    static func moment(_ value: LiquidValue, _ context: FilterContext) -> FilterDate? {
        switch value.resolvedForOutput {
        case .int(let seconds): return FilterDate(seconds: seconds, utcOffset: context.utcOffset)
        case .string(let text), .safe(let text): return moment(text, context)
        default: return nil
        }
    }

    /// The longest text read as a date, in UTF-8 bytes. The longest form read, a weekday, a day, a month and a year
    /// with a time, a fraction and a zone, takes about 60; longer text is not a date and is not tokenised.
    static let maxDateBytes = 128

    private static func moment(_ text: String, _ context: FilterContext) -> FilterDate? {
        guard text.utf8.count <= maxDateBytes else {
            return nil
        }
        let lowered = text.lowercased()
        if lowered == "now" || lowered == "today" {
            return FilterDate(now: context.now, utcOffset: context.utcOffset)
        }
        if !text.isEmpty, text.utf8.allSatisfy(ASCII.isDigit) {
            return Int(text).flatMap { FilterDate(seconds: $0, utcOffset: context.utcOffset) }
        }
        guard let components = DateParser.components(of: text) else {
            return nil
        }
        let offset = components.utcOffset ?? context.utcOffset
        return components.date(now: { FilterDate(now: context.now, utcOffset: offset) }, displayOffset: offset)
    }
}
