/// Ruby's integer division and modulo, which round towards negative infinity, computed without trapping.
enum IntegerMath {
    /// `left / right` rounded down, or `nil` when `right` is zero or the result does not fit.
    static func flooredDivision(_ left: Int, _ right: Int) -> Int? {
        guard right != 0 else {
            return nil
        }
        let (quotient, overflow) = left.dividedReportingOverflow(by: right)
        guard !overflow else {
            return nil
        }
        let remainder = left.remainderReportingOverflow(dividingBy: right).partialValue
        return remainder != 0 && (remainder < 0) != (right < 0) ? quotient - 1 : quotient
    }

    /// `left` modulo `right` with the sign of `right`, or `nil` when `right` is zero.
    static func flooredModulo(_ left: Int, _ right: Int) -> Int? {
        guard right != 0 else {
            return nil
        }
        let remainder = left.remainderReportingOverflow(dividingBy: right).partialValue
        return remainder != 0 && (remainder < 0) != (right < 0) ? remainder + right : remainder
    }
}

extension IntegerMath {
    /// `result × 10 ± digit`, for reading a number digit by digit.
    ///
    /// - Throws: ``FilterError/integerOverflow`` when it does not fit an `Int`.
    static func accumulate(_ result: Int, digit: Int, negative: Bool) throws -> Int {
        let (shifted, shiftOverflow) = result.multipliedReportingOverflow(by: 10)
        let (next, addOverflow) =
            negative ? shifted.subtractingReportingOverflow(digit) : shifted.addingReportingOverflow(digit)
        guard !shiftOverflow, !addOverflow else {
            throw FilterError.integerOverflow
        }
        return next
    }
}
