/// The errors the standard filters throw, worded as Shopify words them where it has a message.
enum FilterError {
    /// A filter called with too few or too many arguments. Like Ruby, the count includes the input.
    static func argumentCount(given: Int, required: Int, optional: Int) -> LiquidError {
        let expected = optional == 0 ? "\(required + 1)" : "\(required + 1)..\(required + optional + 1)"
        return argument("wrong number of arguments (given \(given + 1), expected \(expected))")
    }

    /// An argument a filter cannot use.
    static func argument(_ message: String) -> LiquidError {
        LiquidError(kind: .argument, message: message, location: nil)
    }

    /// A failure while computing a result, such as a division by zero.
    static func render(_ message: String) -> LiquidError {
        LiquidError(kind: .render, message: message, location: nil)
    }

    /// Integer arithmetic whose result does not fit an `Int`.
    static let integerOverflow = render("integer overflow")

    /// Division or modulo by zero.
    static let divisionByZero = render("divided by 0")

    /// An argument that should be an integer and is not.
    static let invalidInteger = argument("invalid integer")

    /// A property that cannot be read from an element, as in `where`, `map` and `sort`.
    static func property(_ property: LiquidValue) -> LiquidError {
        argument("cannot select the property '\(FilterValues.plainText(property))'")
    }

    /// A value built by `filter` that would be larger than ``LiquidLimits/maxAssignBytes``.
    static func assignBytes(_ filter: String, limit: Int) -> LiquidError {
        LiquidError(
            kind: .limitExceeded(.assignBytes),
            message: "The value built by '\(filter)' is larger than the limit of \(limit) bytes",
            location: nil)
    }
}

extension FilterError {
    /// A float that is NaN or infinite where an integer is needed, as Ruby's `FloatDomainError` words it.
    static func floatDomain(_ number: Double) -> LiquidError {
        render("Computation results in '\(RubyFloat.text(number))'\(number.isNaN ? " (Not a Number)" : "")")
    }
}
