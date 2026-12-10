/// A number as Shopify's math filters see one: an integer, or a float computed as an exact decimal where it can be.
enum FilterNumber: Equatable {
    case integer(Int)
    case float(Double)

    /// Shopify's `Utils.to_number`: numbers as they are; a string like `-1.5` as a float, any other string by its
    /// leading integer (`"12px"` is 12, `"px"` is 0); anything else 0.
    ///
    /// - Throws: ``FilterError/integerOverflow`` for a string whose leading integer does not fit an `Int`.
    init(_ value: LiquidValue) throws {
        switch value.resolvedForOutput {
        case .int(let number): self = .integer(number)
        case .double(let number): self = .float(number)
        case .string(let text), .safe(let text): self = try Self.parse(text)
        default: self = .integer(0)
        }
    }

    /// The result as a value: `.int` or `.double`.
    var value: LiquidValue {
        switch self {
        case .integer(let number): .int(number)
        case .float(let number): .double(number)
        }
    }

    /// The number as a `Double`.
    var double: Double {
        switch self {
        case .integer(let number): Double(number)
        case .float(let number): number
        }
    }

    /// The number as an exact decimal, or `nil` when it has none.
    var decimal: DecimalNumber? {
        switch self {
        case .integer(let number): DecimalNumber(number)
        case .float(let number): DecimalNumber(number)
        }
    }

    private static func parse(_ text: String) throws -> FilterNumber {
        let bytes = Array(RubyInteger.numericText(text).utf8)
        let trimmed = TextScanning.trimmed(bytes[...], ASCII.isWhitespace)
        // Whether the whole string is a decimal depends on bytes past the prefix, which are not read; a longer string
        // is read as its leading integer.
        let isWhole = text.utf8.count <= RubyInteger.maxNumericBytes
        if isWhole, isDecimal(trimmed), let number = Double(String(decoding: trimmed, as: UTF8.self)) {
            return .float(number)
        }
        return .integer(try leadingInteger(bytes))
    }

    /// Whether `bytes` match Ruby's `/\A-?\d+\.\d+\z/`.
    private static func isDecimal(_ bytes: ArraySlice<UInt8>) -> Bool {
        let unsigned = bytes.first == UInt8(ascii: "-") ? bytes.dropFirst() : bytes
        guard let point = unsigned.firstIndex(of: UInt8(ascii: ".")) else {
            return false
        }
        let whole = unsigned[..<point]
        let fraction = unsigned[(point + 1)...]
        return !whole.isEmpty && !fraction.isEmpty && whole.allSatisfy(ASCII.isDigit)
            && fraction.allSatisfy(ASCII.isDigit)
    }

    /// Ruby's `String#to_i`: leading whitespace, a sign, then digits with single underscores between them.
    static func leadingInteger(_ bytes: [UInt8]) throws -> Int {
        var position = bytes.firstIndex { !ASCII.isWhitespace($0) } ?? bytes.count
        var negative = false
        if position < bytes.count, bytes[position] == UInt8(ascii: "-") || bytes[position] == UInt8(ascii: "+") {
            negative = bytes[position] == UInt8(ascii: "-")
            position += 1
        }
        var result = 0
        while position < bytes.count {
            let byte = bytes[position]
            let isSeparator =
                byte == UInt8(ascii: "_") && position > 0 && ASCII.isDigit(bytes[position - 1])
                && position + 1 < bytes.count && ASCII.isDigit(bytes[position + 1])
            guard ASCII.isDigit(byte) || isSeparator else {
                break
            }
            position += 1
            if isSeparator {
                continue
            }
            result = try IntegerMath.accumulate(result, digit: Int(byte - UInt8(ascii: "0")), negative: negative)
        }
        return result
    }
}
