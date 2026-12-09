/// Splits markup into expression tokens on demand, following Shopify's strict lexer.
struct ExpressionLexer {
    private let source: [UInt8]
    private var position: Int
    private let end: Int

    init(source: [UInt8], range: Range<Int>) {
        self.source = source
        position = range.lowerBound
        end = range.upperBound
    }

    mutating func next() -> ExpressionToken {
        while position < end && ASCII.isWhitespace(source[position]) {
            position += 1
        }
        let start = position
        guard start < end else {
            return ExpressionToken(kind: .end, start: end, end: end)
        }
        let kind = lexToken(source[start])
        return ExpressionToken(kind: kind, start: start, end: position)
    }

    private mutating func lexToken(_ byte: UInt8) -> ExpressionTokenKind {
        if ASCII.isQuote(byte) {
            return lexString(quote: byte)
        }
        if ASCII.isDigit(byte) || (byte == ASCII.dash && isDigit(at: position + 1)) {
            return lexNumber()
        }
        if ASCII.isIdentifierStart(byte) {
            return lexIdentifier()
        }
        if let comparison = lexComparison(byte) {
            return comparison
        }
        return lexPunctuation(byte)
    }

    private mutating func lexString(quote: UInt8) -> ExpressionTokenKind {
        guard let close = source[(position + 1)..<end].firstIndex(of: quote) else {
            position = end
            return .invalid
        }
        position = close + 1
        return .string
    }

    private mutating func lexNumber() -> ExpressionTokenKind {
        position += 1
        skipDigits()
        guard position + 1 < end, source[position] == ASCII.dot, isDigit(at: position + 1) else {
            return .integer
        }
        position += 1
        skipDigits()
        return .float
    }

    private mutating func lexIdentifier() -> ExpressionTokenKind {
        let start = position
        while position < end && (ASCII.isWord(source[position]) || source[position] == ASCII.dash) {
            position += 1
        }
        if position < end && source[position] == ASCII.question {
            position += 1
        }
        let isContains = source[start..<position].elementsEqual(Keyword.contains)
        guard isContains, position < end, ASCII.isWhitespace(source[position]) else {
            return .identifier
        }
        return .comparison(.contains)
    }

    private mutating func lexComparison(_ byte: UInt8) -> ExpressionTokenKind? {
        let next = position + 1 < end ? source[position + 1] : 0
        let (kind, length): (ComparisonOperator?, Int) =
            switch (byte, next) {
            case (ASCII.equals, ASCII.equals): (.equal, 2)
            case (ASCII.bang, ASCII.equals): (.notEqual, 2)
            case (ASCII.lessThan, ASCII.greaterThan): (.notEqual, 2)
            case (ASCII.lessThan, ASCII.equals): (.lessThanOrEqual, 2)
            case (ASCII.greaterThan, ASCII.equals): (.greaterThanOrEqual, 2)
            case (ASCII.lessThan, _): (.lessThan, 1)
            case (ASCII.greaterThan, _): (.greaterThan, 1)
            default: (nil, 0)
            }
        guard let kind else {
            return nil
        }
        position += length
        return .comparison(kind)
    }

    private mutating func lexPunctuation(_ byte: UInt8) -> ExpressionTokenKind {
        position += 1
        switch byte {
        case ASCII.dot:
            guard position < end, source[position] == ASCII.dot else {
                return .dot
            }
            position += 1
            return .dotDot
        case ASCII.pipe: return .pipe
        case ASCII.colon: return .colon
        case ASCII.comma: return .comma
        case ASCII.openSquare: return .openSquare
        case ASCII.closeSquare: return .closeSquare
        case ASCII.openRound: return .openRound
        case ASCII.closeRound: return .closeRound
        case ASCII.question: return .question
        case ASCII.dash: return .dash
        default: return .invalid
        }
    }

    private mutating func skipDigits() {
        while position < end && ASCII.isDigit(source[position]) {
            position += 1
        }
    }

    private func isDigit(at offset: Int) -> Bool {
        offset < end && ASCII.isDigit(source[offset])
    }
}
