/// A comparison operator.
package enum ComparisonOperator: Sendable, Hashable {
    /// `==`.
    case equal
    /// `!=` or `<>`.
    case notEqual
    /// `<`.
    case lessThan
    /// `>`.
    case greaterThan
    /// `<=`.
    case lessThanOrEqual
    /// `>=`.
    case greaterThanOrEqual
    /// `contains`: a substring of a string, or an element of an array.
    case contains
}

extension ComparisonOperator {
    /// Every way an operator is written, for the lax parser, which reads operators as runs of bytes.
    static let spellings: [(bytes: [UInt8], comparison: ComparisonOperator)] = [
        (Array("==".utf8), .equal), (Array("!=".utf8), .notEqual), (Array("<>".utf8), .notEqual),
        (Array("<".utf8), .lessThan), (Array(">".utf8), .greaterThan), (Array("<=".utf8), .lessThanOrEqual),
        (Array(">=".utf8), .greaterThanOrEqual), (Keyword.contains, .contains),
    ]
}
