/// Two values that cannot be compared, such as a number and a string. The renderer reports it as an
/// ``LiquidError/Kind/argument`` error at the comparison.
package struct ComparisonFailure: Error {
    /// What went wrong, worded as Ruby words it.
    package let message: String
}
