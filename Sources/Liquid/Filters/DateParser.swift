/// Reads the date strings the `date` filter accepts, without Foundation or a time zone database.
///
/// A string is read as a list of parts, in any order, separated by spaces, commas or a `T`:
///
/// - a date: `2016-03-14`, `2016/03/14`, `03/14/2016`, `3/14`, or a month name (`March`, `Mar`, `Sept`) with a day
///   and a year (`14 March 2016`, `March 14, 2016`, `Mar 14th 16`); a two-digit year is 1969–2068;
/// - a time: `10:15`, `10:15:30`, `10:15:30.25`, optionally with `am` or `pm`, or an hour with `am` or `pm` (`3pm`);
/// - a zone, after the time or alone: `Z`, `UTC`, `GMT`, a US or common abbreviation such as `EST` or `CET`, or an
///   offset (`+05:30`, `-0800`, `+05`, `UTC+2`);
/// - a weekday name, which is ignored, as are other words.
///
/// Fields that are missing are taken from the render's `now`, as Ruby's `Time.parse` takes them. A string with no
/// date and no time, a number left over, or a field out of range is not a date.
struct DateParser {
    private let tokens: [DateToken]
    private var position = 0
    private var components = DateComponents()
    private var monthNamed = false
    private var looseNumbers: [String] = []

    private init(tokens: [DateToken]) {
        self.tokens = tokens
    }

    /// The fields of `text`, or `nil` when it is not a date.
    static func components(of text: String) -> DateComponents? {
        var parser = DateParser(tokens: DateToken.tokens(text))
        return parser.parse()
    }

    private mutating func parse() -> DateComponents? {
        while position < tokens.count {
            guard readPart() else {
                return nil
            }
        }
        guard assignLooseNumbers(), !components.isEmpty else {
            return nil
        }
        return components
    }

    /// Reads the part at `position`, returning `false` when the string cannot be a date.
    private mutating func readPart() -> Bool {
        if readNumericDate() || readTime() || readZone() {
            return true
        }
        switch tokens[position] {
        case .number(let digits):
            looseNumbers.append(digits)
        case .word(let word):
            if let month = DateNames.month(word) {
                guard components.month == nil else {
                    return false
                }
                components.month = month
                monthNamed = true
            }
        case .symbol:
            break
        }
        position += 1
        return true
    }

    // MARK: Dates

    private mutating func readNumericDate() -> Bool {
        guard components.month == nil, let first = number(at: position), let separator = symbol(at: position + 1),
            separator == UInt8(ascii: "-") || separator == UInt8(ascii: "/"), let second = number(at: position + 2)
        else {
            return false
        }
        let third = symbol(at: position + 3) == separator ? number(at: position + 4) : nil
        guard let (year, month, day) = numericDate(first, second, third, separator: separator) else {
            return false
        }
        components.year = year
        components.month = month
        components.day = day
        position += third == nil ? 3 : 5
        return true
    }

    private func numericDate(_ first: String, _ second: String, _ third: String?, separator: UInt8)
        -> (Int?, Int, Int)?
    {
        guard let third else {
            return separator == UInt8(ascii: "/") && first.count <= 2 && second.count <= 2
                ? (nil, Int(first) ?? 0, Int(second) ?? 0) : nil
        }
        if first.count == 4 && second.count <= 2 && third.count <= 2 {
            return (Int(first), Int(second) ?? 0, Int(third) ?? 0)
        }
        guard separator == UInt8(ascii: "/"), first.count <= 2, second.count <= 2, third.count == 4 else {
            return nil
        }
        return (Int(third), Int(first) ?? 0, Int(second) ?? 0)
    }

    // MARK: Times

    private mutating func readTime() -> Bool {
        guard components.hour == nil, let hourDigits = number(at: position), hourDigits.count <= 2 else {
            return false
        }
        if symbol(at: position + 1) == UInt8(ascii: ":"), let minute = number(at: position + 2), minute.count == 2 {
            position += 3
            components.minute = Int(minute)
            readSeconds()
        } else if meridiem(at: position + 1) == nil {
            return false
        } else {
            position += 1
        }
        applyMeridiem(to: Int(hourDigits) ?? 0)
        return true
    }

    private mutating func readSeconds() {
        guard symbol(at: position) == UInt8(ascii: ":"), let second = number(at: position + 1), second.count == 2 else {
            return
        }
        components.second = Int(second)
        position += 2
        let separator = symbol(at: position)
        guard separator == UInt8(ascii: ".") || separator == UInt8(ascii: ","), let fraction = number(at: position + 1)
        else {
            return
        }
        let nineDigits = String((fraction + "000000000").prefix(9))
        components.nanoseconds = Int(nineDigits)
        position += 2
    }

    /// Sets the hour, read on a 12-hour clock when `am` or `pm` follows as Ruby reads it: the hour modulo 12, plus
    /// 12 after noon. `0:30 am` is 00:30 and `13 pm` is 13:00.
    private mutating func applyMeridiem(to hour: Int) {
        guard let isAfternoon = meridiem(at: position) else {
            components.hour = hour
            return
        }
        position += 1
        components.hour = hour % 12 + (isAfternoon ? 12 : 0)
    }

    /// Whether the token at `index` is `pm` (`true`) or `am` (`false`), or `nil` when it is neither.
    private func meridiem(at index: Int) -> Bool? {
        switch word(at: index) {
        case "am": false
        case "pm": true
        default: nil
        }
    }

    // MARK: Zones

    private mutating func readZone() -> Bool {
        if let name = word(at: position), let offset = DateNames.zoneOffset(name) {
            position += 1
            components.utcOffset = offset + (readOffset() ?? 0)
            return true
        }
        guard components.hour != nil, components.utcOffset == nil, let offset = readOffset() else {
            return false
        }
        components.utcOffset = offset
        return true
    }

    /// Reads `+h`, `+hh`, `+hmm`, `+hhmm` or `+hh:mm` at `position`, in seconds east of UTC.
    private mutating func readOffset() -> Int? {
        guard let sign = symbol(at: position), sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-"),
            let digits = number(at: position + 1), digits.count <= 4
        else {
            return nil
        }
        let hourDigits = digits.count <= 2 ? digits.count : digits.count - 2
        var hours = Int(digits.prefix(hourDigits)) ?? 0
        var minutes = Int(digits.dropFirst(hourDigits)) ?? 0
        position += 2
        if digits.count <= 2, symbol(at: position) == UInt8(ascii: ":"), let more = number(at: position + 1),
            more.count == 2
        {
            minutes = Int(more) ?? 0
            position += 2
        }
        hours = min(hours, 23)
        let offset = hours * 3600 + min(minutes, 59) * 60
        return sign == UInt8(ascii: "-") ? -offset : offset
    }

    // MARK: Loose numbers

    /// Gives the numbers no other part took to the day and year of a named month.
    private mutating func assignLooseNumbers() -> Bool {
        guard !looseNumbers.isEmpty else {
            return true
        }
        guard monthNamed, components.day == nil, looseNumbers.count <= 2 else {
            return false
        }
        var numbers = looseNumbers
        if let dayIndex = numbers.firstIndex(where: { $0.count <= 2 }) {
            components.day = Int(numbers.remove(at: dayIndex))
        }
        guard let year = numbers.first else {
            return true
        }
        guard numbers.count == 1, year.count <= 4, let value = Int(year) else {
            return false
        }
        components.year = year.count <= 2 ? value + (value >= 69 ? 1900 : 2000) : value
        return true
    }

    // MARK: Tokens

    private func number(at index: Int) -> String? {
        index < tokens.count ? tokens[index].digits : nil
    }

    private func word(at index: Int) -> String? {
        index < tokens.count ? tokens[index].word : nil
    }

    private func symbol(at index: Int) -> UInt8? {
        guard index < tokens.count, case .symbol(let byte) = tokens[index] else {
            return nil
        }
        return byte
    }
}
