/// The field of a date one strftime conversion names, before flags and width are applied.
enum StrftimeField {
    /// A number with its default width and padding byte.
    case number(Int, width: Int, pad: UInt8)
    /// A name; `lowersOnSwap` when the `#` flag lowers it (`%p`) rather than raising it.
    case text(String, lowersOnSwap: Bool)
    /// A fraction of a second with its default number of digits.
    case fraction(Int, digits: Int)
    /// Text written as it is, whatever the flags.
    case literal(String)

    private static let zero = UInt8(ascii: "0")
    private static let space = UInt8(ascii: " ")

    /// The field `conversion` names, or `nil` when it names none.
    init?(_ conversion: UInt8, _ date: FilterDate, colons: Int) {
        if let field = Self.dateField(conversion, date) ?? Self.timeField(conversion, date) {
            self = field
            return
        }
        guard let field = Self.otherField(conversion, date, colons: colons) else {
            return nil
        }
        self = field
    }

    private static func dateField(_ conversion: UInt8, _ date: FilterDate) -> StrftimeField? {
        switch Unicode.Scalar(conversion) {
        case "Y": return .number(date.year, width: 4, pad: zero)
        case "C": return .number(IntegerMath.flooredDivision(date.year, 100) ?? 0, width: 2, pad: zero)
        case "y": return .number(IntegerMath.flooredModulo(date.year, 100) ?? 0, width: 2, pad: zero)
        case "m": return .number(date.month, width: 2, pad: zero)
        case "d": return .number(date.day, width: 2, pad: zero)
        case "e": return .number(date.day, width: 2, pad: space)
        case "j": return .number(date.dayOfYear, width: 3, pad: zero)
        case "B": return .text(DateNames.months[date.month - 1], lowersOnSwap: false)
        case "b", "h": return .text(String(DateNames.months[date.month - 1].prefix(3)), lowersOnSwap: false)
        case "A": return .text(DateNames.weekdays[date.weekday], lowersOnSwap: false)
        case "a": return .text(String(DateNames.weekdays[date.weekday].prefix(3)), lowersOnSwap: false)
        case "u": return .number(date.weekday == 0 ? 7 : date.weekday, width: 1, pad: zero)
        case "w": return .number(date.weekday, width: 1, pad: zero)
        case "G": return .number(date.isoWeek.year, width: 4, pad: zero)
        case "g": return .number(IntegerMath.flooredModulo(date.isoWeek.year, 100) ?? 0, width: 2, pad: zero)
        case "V": return .number(date.isoWeek.week, width: 2, pad: zero)
        case "U": return .number((date.dayOfYear - 1 + 7 - date.weekday) / 7, width: 2, pad: zero)
        case "W": return .number((date.dayOfYear - 1 + 7 - (date.weekday + 6) % 7) / 7, width: 2, pad: zero)
        default: return nil
        }
    }

    private static func timeField(_ conversion: UInt8, _ date: FilterDate) -> StrftimeField? {
        let twelveHour = date.hour % 12 == 0 ? 12 : date.hour % 12
        switch Unicode.Scalar(conversion) {
        case "H": return .number(date.hour, width: 2, pad: zero)
        case "k": return .number(date.hour, width: 2, pad: space)
        case "I": return .number(twelveHour, width: 2, pad: zero)
        case "l": return .number(twelveHour, width: 2, pad: space)
        case "M": return .number(date.minute, width: 2, pad: zero)
        case "S": return .number(date.second, width: 2, pad: zero)
        case "L": return .fraction(date.nanoseconds, digits: 3)
        case "N": return .fraction(date.nanoseconds, digits: 9)
        case "p": return .text(date.hour < 12 ? "AM" : "PM", lowersOnSwap: true)
        case "P": return .text(date.hour < 12 ? "am" : "pm", lowersOnSwap: false)
        case "s": return .number(date.seconds, width: 1, pad: zero)
        default: return nil
        }
    }

    private static func otherField(_ conversion: UInt8, _ date: FilterDate, colons: Int) -> StrftimeField? {
        switch Unicode.Scalar(conversion) {
        case "z": return .literal(offset(date.utcOffset, colons: colons))
        case "Z": return .text(date.utcOffset == 0 ? "UTC" : "", lowersOnSwap: true)
        case "n": return .literal("\n")
        case "t": return .literal("\t")
        case "%": return .literal("%")
        default: return nil
        }
    }

    /// `+hhmm`, `+hh:mm` with one colon, `+hh:mm:ss` with two.
    private static func offset(_ seconds: Int, colons: Int) -> String {
        let magnitude = seconds.magnitude
        let parts = [magnitude / 3600, magnitude / 60 % 60, magnitude % 60].map { $0 < 10 ? "0\($0)" : "\($0)" }
        let sign = seconds < 0 ? "-" : "+"
        switch colons {
        case 0: return sign + parts[0] + parts[1]
        case 1: return sign + parts[0] + ":" + parts[1]
        default: return sign + parts.joined(separator: ":")
        }
    }
}
