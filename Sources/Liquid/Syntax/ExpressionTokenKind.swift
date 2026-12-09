/// What an ``ExpressionToken`` is.
enum ExpressionTokenKind: Equatable {
    case identifier
    case string
    case integer
    case float
    case comparison(ComparisonOperator)
    case dotDot
    case dot
    case pipe
    case colon
    case comma
    case openSquare
    case closeSquare
    case openRound
    case closeRound
    case question
    case dash
    case end
    /// A byte no token starts with, or an unterminated string.
    case invalid
}
