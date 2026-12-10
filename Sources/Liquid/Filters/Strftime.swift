/// Formats a ``FilterDate`` with Ruby's `Time#strftime` directives, within a filter's limit.
///
/// Every directive of Ruby's `Time#strftime` is supported, with the `-`, `_`, `0`, `^` and `#` flags, a width, and
/// `:` and `::` for `%z`. `%Z` is `UTC` at offset zero and empty otherwise, since there is no time zone database to
/// name other offsets. An unknown directive is written as it is.
enum Strftime {
    private static let composites: [UInt8: String] = [
        UInt8(ascii: "c"): "%a %b %e %H:%M:%S %Y",
        UInt8(ascii: "D"): "%m/%d/%y",
        UInt8(ascii: "x"): "%m/%d/%y",
        UInt8(ascii: "F"): "%Y-%m-%d",
        UInt8(ascii: "T"): "%H:%M:%S",
        UInt8(ascii: "X"): "%H:%M:%S",
        UInt8(ascii: "R"): "%H:%M",
        UInt8(ascii: "r"): "%I:%M:%S %p",
        UInt8(ascii: "v"): "%e-%^b-%4Y",
        UInt8(ascii: "+"): "%a %b %e %H:%M:%S %Z %Y",
    ]

    /// The points each directive scores: expanding one builds a few strings, as a node's work does several times
    /// over. A composite such as `%c` scores this for itself and again for each directive it stands for.
    static let pointsPerDirective = 6
    /// The bytes of padding a point pays for: writing padding costs more per byte than reading text.
    static let paddingBytesPerPoint = 8

    /// `format` with each directive replaced by the field of `date` it names.
    static func format(_ date: FilterDate, _ format: String, _ run: FilterRun) throws -> String {
        let bytes = Array(format.utf8)
        var builder = run.textBuilder()
        var position = 0
        while position < bytes.count {
            guard bytes[position] == UInt8(ascii: "%") else {
                try builder.append(byte: bytes[position])
                position += 1
                continue
            }
            try run.budget.step(reading: pointsPerDirective * LiquidValue.textBytesPerPoint)
            let directive = StrftimeDirective(bytes, at: position)
            if let text = try expand(directive, date, run) {
                try builder.append(text)
            } else {
                try builder.append(contentsOf: bytes[position..<directive.end])
            }
            position = directive.end
        }
        return builder.string
    }

    /// The text of one directive, or `nil` when it is not one Ruby knows.
    private static func expand(_ directive: StrftimeDirective, _ date: FilterDate, _ run: FilterRun) throws
        -> String?
    {
        guard let conversion = directive.conversion else {
            return nil
        }
        if let composite = composites[conversion] {
            return try padded(textCase(format(date, composite, run), directive, swapLowers: false), directive, run)
        }
        if let field = StrftimeField(conversion, date, colons: directive.colons) {
            return try render(field, directive, run)
        }
        return nil
    }

    private static func render(_ field: StrftimeField, _ directive: StrftimeDirective, _ run: FilterRun) throws
        -> String
    {
        switch field {
        case .number(let value, let width, let pad):
            return try number(value, width: directive.width ?? width, pad: directive.padding ?? pad, directive, run)
        case .text(let text, let lowersOnSwap):
            return try padded(textCase(text, directive, swapLowers: lowersOnSwap), directive, run)
        case .fraction(let nanoseconds, let digits):
            return try fraction(nanoseconds, digits: directive.width ?? digits, run)
        case .literal(let text):
            return text
        }
    }

    private static func number(
        _ value: Int, width: Int, pad: UInt8, _ directive: StrftimeDirective, _ run: FilterRun
    ) throws -> String {
        let digits = String(value.magnitude)
        let sign = value < 0 ? "-" : ""
        guard !directive.noPadding, digits.count < width else {
            return sign + digits
        }
        try run.check(bytes: width)
        try chargePadding(width, run)
        let padding = String(repeating: Character(Unicode.Scalar(pad)), count: width - digits.count)
        return pad == UInt8(ascii: "0") ? sign + padding + digits : padding + sign + digits
    }

    private static func fraction(_ nanoseconds: Int, digits: Int, _ run: FilterRun) throws -> String {
        let nine = String(nanoseconds)
        let padded = String(repeating: "0", count: max(0, 9 - nine.count)) + nine
        guard digits > 9 else {
            return String(padded.prefix(digits))
        }
        try run.check(bytes: digits)
        try chargePadding(digits, run)
        return padded + String(repeating: "0", count: digits - 9)
    }

    /// Scores writing `bytes` of padding, at ``paddingBytesPerPoint``.
    private static func chargePadding(_ bytes: Int, _ run: FilterRun) throws {
        try run.budget.step(reading: bytes / paddingBytesPerPoint * LiquidValue.textBytesPerPoint)
    }

    private static func textCase(_ text: String, _ directive: StrftimeDirective, swapLowers: Bool) -> String {
        if directive.swapCase {
            return swapLowers ? text.lowercased() : text.uppercased()
        }
        return directive.uppercase ? text.uppercased() : text
    }

    private static func padded(_ text: String, _ directive: StrftimeDirective, _ run: FilterRun) throws -> String {
        guard !directive.noPadding, let width = directive.width, text.utf8.count < width else {
            return text
        }
        try run.check(bytes: width)
        try chargePadding(width, run)
        let pad = Character(Unicode.Scalar(directive.padding ?? UInt8(ascii: " ")))
        return String(repeating: pad, count: width - text.utf8.count) + text
    }
}
