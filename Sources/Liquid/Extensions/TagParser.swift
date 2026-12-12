/// Reads the markup of a custom tag the way the standard tags read theirs: expressions, filters, words and
/// punctuation, left to right.
///
/// The parser hands one to ``LiquidTag/parse(_:)`` for each occurrence of a tag. It reads from a cursor that starts
/// after the tag's name; each method reads the next part of the markup and moves past it:
///
/// ```swift
/// // {% paginate collection.products by 12 %}
/// let items = try parser.parseExpression()
/// guard parser.consume("by") else {
///     throw parser.syntaxError("Expected 'by' in paginate")
/// }
/// let pageSize = try parser.parseExpression()
/// try parser.expectEnd()
/// ```
///
/// Errors are ``LiquidError`` values located at the part of the markup the cursor reached. Expressions nest within
/// ``LiquidLimits/maxParseDepth``, and filters are resolved as the template is parsed, as they are everywhere else.
///
/// The environment's ``SyntaxMode`` applies as it does to the standard tags. In ``SyntaxMode/strict`` markup that
/// Shopify's strict grammar rejects is an error. In ``SyntaxMode/lax`` and ``SyntaxMode/warn`` an expression the
/// strict grammar cannot read is read the way Shopify's lax parser reads it, an undefined filter returns its input,
/// and ``expectEnd()`` ignores what is left; ``SyntaxMode/warn`` records each of those problems in the template's
/// ``Template/warnings``.
///
/// A parser lives only while the tag is parsed. Keep what it returns, ``LiquidExpression`` and ``LiquidBody``
/// values, in the tag's node.
public struct TagParser {
    /// The name of the tag, or of the clause, whose markup this is, as the template wrote it: for a tag registered
    /// under several names, the one this occurrence uses.
    public let name: String
    /// The body of a ``LiquidBlock``, up to its first clause or its end tag. Empty for a tag without a body.
    public let body: LiquidBody
    /// The clauses of a ``LiquidBlock``, in order, each with its markup and the body that follows it. Empty for a
    /// tag without a body.
    public var clauses: [BlockClause]
    /// The body of a block whose ``LiquidBlock/bodyIsVerbatim`` is `true`, exactly as written between the opening
    /// tag and the end tag; `nil` for any other tag.
    ///
    /// ```swift
    /// // {% highlight 'liquid' %}{{ product.title }}{% endhighlight %}
    /// let language = try parser.parseExpression()
    /// try parser.expectEnd()
    /// let code = parser.verbatimBody ?? ""
    /// // code == "{{ product.title }}"
    /// ```
    public let verbatimBody: String?

    let context: ParseContext
    /// What this parser and those of the same tag's clauses handed out, kept in the tag's node for analysis.
    let parts: CustomParts
    private let markupRange: Range<Int>
    /// The offset of the tag, or of the clause, whose markup this is.
    let tagOffset: Int
    private var cursor: ExpressionParser
    /// Where the strict grammar last failed, outside strict mode. Expressions before it are read the lax way at
    /// once, so that a long markup the strict grammar reads to its end before failing is not read again for each
    /// expression in it.
    private var strictFailure = 0
    private let stallWatch = StallWatch()

    init(
        context: ParseContext, name: String, markup: Range<Int>, offset: Int, parts: CustomParts,
        body: LiquidBody = LiquidBody(),
        clauses: [BlockClause] = [], verbatimBody: String? = nil
    ) {
        self.context = context
        self.parts = parts
        self.name = name
        markupRange = markup
        tagOffset = offset
        self.body = body
        self.clauses = clauses
        self.verbatimBody = verbatimBody
        cursor = ExpressionParser(context: context, markup: markup)
    }

    /// The whole markup: the text between the tag's name and `%}`.
    public var markup: String {
        context.text(markupRange)
    }

    /// Where the tag starts in the template.
    public var location: TemplateLocation {
        context.location(at: tagOffset)
    }

    /// The environment the template is parsed with.
    public var environment: Environment {
        context.environment
    }

    /// Whether the cursor has read the whole markup, apart from whitespace.
    ///
    /// A loop such as `while !parser.isAtEnd { … }` must read something on every turn or throw. One that does not,
    /// because each read it tries finds something else and reads nothing, is ended: after 16 answers in a row at
    /// the same place, this answers `true`, and ``expectEnd()`` then reports the markup left.
    public var isAtEnd: Bool {
        cursor.current.kind == .end || stallWatch.hasStalled(at: cursor.current.start)
    }

    // MARK: Reading

    /// Reads one expression: a literal, a variable path such as `product.images[0].src`, or a range such as
    /// `(1..limit)`, without filters.
    ///
    /// - Returns: The expression, to evaluate when the tag renders.
    /// - Throws: ``LiquidError`` when the markup has no expression here, or when it nests too deeply.
    public mutating func parseExpression() throws -> LiquidExpression {
        let context = self.context
        let expression = try Self.locating(context) { try readExpression() }
        return parts.record(.value(FilteredExpression(expression: expression)), origin: tagOffset)
    }

    /// Reads the rest of the markup as an output reads its markup: a value followed by filters, such as
    /// `product.title | upcase | truncate: 20`. Empty markup is `nil`.
    ///
    /// - Returns: The expression and its filters, to evaluate when the tag renders.
    /// - Throws: ``LiquidError`` when the markup is not a value with filters, or uses a filter the environment does
    ///   not define, in ``SyntaxMode/strict``.
    public mutating func parseFilteredExpressionToEnd() throws -> LiquidExpression {
        let context = self.context
        let range = remainder
        let value = try Self.locating(context) {
            try Parser(context: context).parseFilteredMarkup(range, tagOffset: tagOffset)
        }
        moveToEnd()
        return parts.record(.value(value), origin: tagOffset)
    }

    /// Reads the rest of the markup as `if` reads its condition: comparisons joined by `and` and `or`, such as
    /// `product.available and product.price > 10`.
    ///
    /// - Returns: The condition, which evaluates to `true` or `false` when the tag renders.
    /// - Throws: ``LiquidError`` when the markup is not a condition.
    public mutating func parseConditionToEnd() throws -> LiquidExpression {
        let context = self.context
        let range = remainder
        let condition = try Self.locating(context) { try readCondition(in: range) }
        moveToEnd()
        return parts.record(.condition(condition), origin: tagOffset)
    }

    /// Reads a keyword argument, `name: expression`, if the markup has one here.
    ///
    /// - Returns: The argument's name and value, or `nil`, reading nothing, when the next words are not a name
    ///   followed by `:`.
    /// - Throws: ``LiquidError`` when the value is not an expression.
    public mutating func parseKeywordArgument() throws -> (name: String, value: LiquidExpression)? {
        guard cursor.current.kind == .identifier, cursor.peek().kind == .colon else {
            return nil
        }
        let name = context.text(cursor.current.range)
        cursor.advance()
        cursor.advance()
        return (name, try parseExpression())
    }

    /// Reads a word, such as a variable name to assign, if the markup has one here.
    ///
    /// - Returns: The word, or `nil`, reading nothing, when the markup has something else here.
    public mutating func parseWord() -> String? {
        guard cursor.current.kind == .identifier else {
            return nil
        }
        let word = context.text(cursor.current.range)
        cursor.advance()
        return word
    }

    /// Reads `text`, a word such as `by` or punctuation such as `,` or `:`, if it comes next.
    ///
    /// - Parameter text: The word or punctuation expected.
    /// - Returns: Whether it came next and was read; when it did not, nothing is read.
    public mutating func consume(_ text: String) -> Bool {
        guard cursor.current.kind != .end, context.text(cursor.current.range) == text else {
            return false
        }
        cursor.advance()
        return true
    }

    /// Checks that the whole markup has been read.
    ///
    /// In ``SyntaxMode/lax`` and ``SyntaxMode/warn`` what is left is ignored, and recorded as a warning in
    /// ``SyntaxMode/warn``.
    ///
    /// - Throws: ``LiquidError`` in ``SyntaxMode/strict`` when markup is left.
    public mutating func expectEnd() throws {
        guard cursor.current.kind != .end else {
            return
        }
        let failure = cursor.unexpected(expecting: "the end of the markup")
        try Self.locating(context) { try context.tolerate(failure) }
        moveToEnd()
    }

    /// Records `message` as a warning located where the cursor is, in ``SyntaxMode/warn``, as the standard tags record
    /// what they recover from; it does nothing in the other modes.
    ///
    /// Use it for markup your tag accepts but that is probably a mistake. Like every warning it counts towards the
    /// first 100 that ``Template/warnings`` keeps.
    ///
    /// - Parameter message: What is wrong with the markup.
    public mutating func warn(_ message: String) {
        context.recordWarning(ParseFailure.syntax(message, at: cursor.current.start))
    }

    /// A ``LiquidError/Kind/syntax`` error with `message`, located where the cursor is, to throw from
    /// ``LiquidTag/parse(_:)``.
    ///
    /// - Parameter message: What is wrong with the markup.
    /// - Returns: The error.
    public func syntaxError(_ message: String) -> LiquidError {
        LiquidError(kind: .syntax, message: message, location: context.location(at: cursor.current.start))
    }

    // MARK: Cursor

    /// The markup from the cursor to the end.
    private var remainder: Range<Int> {
        cursor.current.start..<markupRange.upperBound
    }

    private mutating func moveToEnd() {
        cursor = ExpressionParser(context: context, markup: markupRange.upperBound..<markupRange.upperBound)
    }

    /// The next expression, read with the strict grammar or, when that fails outside strict mode, as Shopify's lax
    /// parser reads the next quoted fragment. Every successful read moves the cursor forward.
    ///
    /// Outside strict mode, the strict grammar is not tried again before the offset where it last failed: it would
    /// fail there again, after reading the same markup, which would make a long markup take quadratic time.
    private mutating func readExpression() throws -> Expression {
        let start = cursor.current.start
        guard context.environment.syntax == .strict || start >= strictFailure else {
            return try readLaxExpression(from: start)
        }
        var strict = cursor
        var failure: Int?
        var resumeLax = false
        let expression = try context.withLaxFallback(
            strict: {
                do {
                    return try strict.parseExpression()
                } catch let parseFailure as ParseFailure {
                    // The failure may be reported before the markup the grammar read to find it.
                    failure = max(parseFailure.offset, strict.current.start)
                    throw parseFailure
                }
            },
            lax: {
                resumeLax = true
                return .literal(.null)
            }
        )
        strictFailure = max(strictFailure, failure ?? 0)
        guard !resumeLax else {
            return try readLaxExpression(from: start)
        }
        cursor = strict
        return expression
    }

    /// The quoted fragment at `start`, read as Shopify's lax parser reads an expression.
    private mutating func readLaxExpression(from start: Int) throws -> Expression {
        let end = markupRange.upperBound
        let fragment = try Self.laxFragment(context, from: start, to: end)
        cursor = ExpressionParser(context: context, markup: fragment.upperBound..<end)
        return try LaxParser(context: context, markup: fragment, tagOffset: start).expression(fragment, depth: 0)
    }

    /// The condition in `range`, read as `if` reads one.
    private func readCondition(in range: Range<Int>) throws -> Condition {
        let context = self.context
        let tagName = name
        var strict = ExpressionParser(context: context, markup: range)
        let lax = LaxParser(context: context, markup: range, tagOffset: tagOffset)
        return try context.withLaxFallback(
            strict: {
                let condition = try strict.parseCondition()
                try strict.expectEnd()
                return condition
            },
            lax: { try lax.condition(tagName: tagName) }
        )
    }

    private static func laxFragment(_ context: ParseContext, from start: Int, to end: Int) throws -> Range<Int> {
        let scanner = LaxScanner(source: context.source)
        let fragmentStart = scanner.skipWhitespace(from: start, to: end)
        guard let fragmentEnd = scanner.fragmentEnd(at: fragmentStart, end: end) else {
            throw ParseFailure.syntax("Expected an expression", at: fragmentStart)
        }
        return fragmentStart..<fragmentEnd
    }

    /// Runs `body`, turning a problem it finds into a located ``LiquidError``.
    private static func locating<Result>(_ context: ParseContext, _ body: () throws -> Result) throws -> Result {
        do {
            return try body()
        } catch let failure as ParseFailure {
            throw context.error(failure)
        }
    }
}

@available(*, unavailable)
extension TagParser: Sendable {}
