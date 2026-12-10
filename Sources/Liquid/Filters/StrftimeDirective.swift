/// One `%` directive of a strftime format: its flags, width and conversion, as in `%-d`, `%_3N` or `%::z`.
struct StrftimeDirective {
    /// `-`: no padding.
    var noPadding = false
    /// `_`: pad with spaces, `0`: pad with zeros; `nil` for the conversion's own padding.
    var padding: UInt8?
    /// `^`: upper case.
    var uppercase = false
    /// `#`: change case.
    var swapCase = false
    /// The width written after the flags, or `nil`.
    var width: Int?
    /// The colons before `z`.
    var colons = 0
    /// The conversion character, or `nil` when the format ends first.
    var conversion: UInt8?
    /// The index just past the directive.
    var end: Int

    /// Reads the directive whose `%` is at `start` in `format`.
    init(_ format: [UInt8], at start: Int) {
        end = start + 1
        readFlags(format)
        readWidth(format)
        while end < format.count, format[end] == UInt8(ascii: ":") {
            colons += 1
            end += 1
        }
        if end + 1 < format.count, format[end] == UInt8(ascii: "E") || format[end] == UInt8(ascii: "O") {
            end += 1
        }
        conversion = end < format.count ? format[end] : nil
        end = min(end + 1, format.count)
    }

    private mutating func readFlags(_ format: [UInt8]) {
        while end < format.count {
            switch format[end] {
            case UInt8(ascii: "-"): noPadding = true
            case UInt8(ascii: "_"): padding = UInt8(ascii: " ")
            case UInt8(ascii: "0"): padding = UInt8(ascii: "0")
            case UInt8(ascii: "^"): uppercase = true
            case UInt8(ascii: "#"): swapCase = true
            default: return
            }
            end += 1
        }
    }

    private mutating func readWidth(_ format: [UInt8]) {
        while end < format.count, ASCII.isDigit(format[end]) {
            let digit = Int(format[end] - UInt8(ascii: "0"))
            let (shifted, shiftOverflow) = (width ?? 0).multipliedReportingOverflow(by: 10)
            let (next, addOverflow) = shifted.addingReportingOverflow(digit)
            width = shiftOverflow || addOverflow ? Int.max : next
            end += 1
        }
    }
}
