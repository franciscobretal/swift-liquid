/// Rounding as Ruby's `Integer#round`, `BigDecimal#round`, `ceil` and `floor` do it: halves away from zero, and
/// every conversion to an integer checked.
enum Rounding {
    /// The most decimal places `round` honours; more leave a float as it is.
    static let maxPlaces = 400

    /// `number` rounded to `places`; a negative count rounds to tens, hundreds and so on.
    static func integer(_ number: Int, toPlaces places: Int) throws -> Int {
        guard places < 0 else {
            return number
        }
        guard let rounded = DecimalNumber(number).rounded(toPlaces: places) else {
            throw FilterError.integerOverflow
        }
        return rounded.significand
    }

    /// `number` rounded to `places`, which is zero or negative, as an integer.
    static func wholeNumber(_ number: Double, toPlaces places: Int) throws -> Int {
        guard number.isFinite else {
            throw FilterError.floatDomain(number)
        }
        if let decimal = DecimalNumber(number), let rounded = decimal.rounded(toPlaces: places) {
            return rounded.significand
        }
        let scale = power(of: -places)
        guard let whole = Int(exactly: (number / scale).rounded(.toNearestOrAwayFromZero) * scale) else {
            throw FilterError.integerOverflow
        }
        return whole
    }

    /// `number` rounded to a positive number of `places`, as a float.
    static func float(_ number: Double, toPlaces places: Int) -> Double {
        if let decimal = DecimalNumber(number), let rounded = decimal.rounded(toPlaces: places) {
            return rounded.double
        }
        let scale = power(of: places)
        let scaled = number * scale
        guard scaled.isFinite, scaled.magnitude < 0x1p53 else {
            return number
        }
        return scaled.rounded(.toNearestOrAwayFromZero) / scale
    }

    /// `number` rounded up or down to an integer.
    static func toInteger(_ number: FilterNumber, rule: FloatingPointRoundingRule) throws -> Int {
        switch number {
        case .integer(let value):
            return value
        case .float(let value):
            guard value.isFinite else {
                throw FilterError.floatDomain(value)
            }
            guard let whole = Int(exactly: value.rounded(rule)) else {
                throw FilterError.integerOverflow
            }
            return whole
        }
    }

    private static func power(of exponent: Int) -> Double {
        DecimalDouble.nearest(significand: 1, exponent: exponent)
    }
}
