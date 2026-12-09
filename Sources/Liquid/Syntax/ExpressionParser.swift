/// Parses tag and output markup with Shopify's strict grammar.
struct ExpressionParser {
    let context: ParseContext
    private var lexer: ExpressionLexer
    private var buffered: ExpressionToken?
    private var depth = 0
    private(set) var current: ExpressionToken
    private(set) var previousEnd: Int

    init(context: ParseContext, markup: Range<Int>) {
        self.context = context
        var lexer = ExpressionLexer(source: context.source, range: markup)
        current = lexer.next()
        previousEnd = markup.lowerBound
        self.lexer = lexer
    }

    // MARK: Tokens

    mutating func advance() {
        previousEnd = current.end
        if let next = buffered {
            current = next
            buffered = nil
        } else {
            current = lexer.next()
        }
    }

    mutating func peek() -> ExpressionToken {
        if let next = buffered {
            return next
        }
        let next = lexer.next()
        buffered = next
        return next
    }

    func isIdentifier(_ keyword: [UInt8]) -> Bool {
        current.kind == .identifier && context.matches(current.range, keyword)
    }

    /// Whether the current token is the word `keyword` used as a keyword, not as the name of a `name:` argument.
    mutating func isKeyword(_ keyword: [UInt8]) -> Bool {
        isIdentifier(keyword) && peek().kind != .colon
    }

    mutating func consume(_ kind: ExpressionTokenKind, _ description: String) throws {
        guard current.kind == kind else {
            throw unexpected(expecting: description)
        }
        advance()
    }

    mutating func consumeIdentifier() throws -> String {
        guard current.kind == .identifier else {
            throw unexpected(expecting: "a name")
        }
        let name = context.text(current.range)
        advance()
        return name
    }

    func expectEnd() throws {
        guard current.kind == .end else {
            throw unexpected(expecting: "the end of the markup")
        }
    }

    mutating func enterNesting() throws {
        guard depth < context.maxDepth else {
            throw context.depthExceeded(at: current.start)
        }
        depth += 1
    }

    mutating func exitNesting() {
        depth -= 1
    }

    // MARK: Errors

    func error(_ message: String) -> ParseFailure {
        ParseFailure.syntax(message, at: current.start)
    }

    func unexpected(expecting expected: String) -> ParseFailure {
        switch current.kind {
        case .end: error("Expected \(expected) but the markup ended")
        case .invalid:
            error("Unexpected character '\(context.text(current.start..<min(current.start + 1, current.end)))'")
        default: error("Expected \(expected) but found '\(context.text(current.range))'")
        }
    }
}
