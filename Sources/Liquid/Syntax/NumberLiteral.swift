/// Reads numbers written in templates.
enum NumberLiteral {
    /// `-?digits` as an integer, or as a double when it does not fit an `Int`; `-?digits.digits` as a double. `nil`
    /// when the text is not a number or its value is too large for a finite `Double`, however many digits it has.
    static func parse(_ bytes: ArraySlice<UInt8>) -> LiquidValue? {
        if !bytes.contains(ASCII.dot), let integer = integer(bytes) {
            return .int(integer)
        }
        guard let double = DecimalDouble.nearest(decimal: bytes), double.isFinite else {
            return nil
        }
        return .double(double)
    }

    /// The integer written as `-?digits`, or `nil` when it overflows or is not one.
    static func integer(_ bytes: ArraySlice<UInt8>) -> Int? {
        let negative = bytes.first == ASCII.dash
        let digits = negative ? bytes.dropFirst() : bytes
        guard !digits.isEmpty else {
            return nil
        }
        var value = 0
        for byte in digits {
            guard ASCII.isDigit(byte) else {
                return nil
            }
            let (shifted, overflow) = value.multipliedReportingOverflow(by: 10)
            let digit = Int(byte - ASCII.zero)
            let (sum, carry) =
                negative ? shifted.subtractingReportingOverflow(digit) : shifted.addingReportingOverflow(digit)
            guard !overflow, !carry else {
                return nil
            }
            value = sum
        }
        return value
    }
}
