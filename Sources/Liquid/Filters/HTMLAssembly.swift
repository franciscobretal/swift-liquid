/// How a filter that joins pieces of text (`append`, `prepend`, `join`, `newline_to_br`) treats their HTML
/// safety, so that no plain text comes out unescaped and no safe HTML is escaped twice:
///
/// - When there are pieces and every one is ``LiquidValue/safe(_:)``, the result is safe.
/// - Otherwise, when the render escapes output as HTML and some piece is safe, the plain pieces are escaped as they
///   are joined and the result is safe, as output escaping would have written them.
/// - Otherwise the result is plain text, which output escaping escapes whole.
///
/// With ``OutputEscaping/none``, the text is therefore exactly Shopify's.
struct HTMLAssembly {
    /// Whether plain pieces are escaped as they are joined.
    let escapesPlainText: Bool
    /// Whether the result is safe HTML.
    let isSafe: Bool

    /// The treatment of `pieces`, joined in a render whose output escaping is in `run`'s context.
    init(_ pieces: [LiquidValue], _ run: FilterRun) {
        let safeCount = pieces.count { Self.isSafe($0) }
        escapesPlainText = run.context.outputEscaping == .html && safeCount > 0 && safeCount < pieces.count
        isSafe = (!pieces.isEmpty && safeCount == pieces.count) || escapesPlainText
    }

    /// Whether `value` is safe HTML.
    static func isSafe(_ value: LiquidValue) -> Bool {
        if case .safe = value.resolvedForOutput {
            return true
        }
        return false
    }

    /// Appends the text of `piece` to `builder`, escaped when it is plain and plain pieces are escaped.
    func append(_ piece: LiquidValue, to builder: inout FilterTextBuilder) throws {
        guard escapesPlainText, !Self.isSafe(piece) else {
            try FilterValues.appendText(piece, to: &builder)
            return
        }
        var text = builder.run.textBuilder()
        try FilterValues.appendText(piece, to: &text)
        for byte in text.bytes {
            try HTMLFilters.appendEscaped(byte, to: &builder)
        }
    }

    /// The joined text as a value.
    func result(_ builder: FilterTextBuilder) -> LiquidValue {
        isSafe ? .safe(builder.string) : .string(builder.string)
    }
}
