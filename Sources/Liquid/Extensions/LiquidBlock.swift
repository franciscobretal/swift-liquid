/// A custom tag with a body, closed by an end tag: `{% name markup %}…{% endname %}`.
///
/// A block may divide its body with clauses, the way `else` divides an `if`: the names listed in ``clauseNames``.
/// The parser reads the body as it reads the rest of the template, on its own stack and within
/// ``LiquidLimits/maxParseDepth``, and calls ``LiquidTag/parse(_:)`` once the end tag is reached, with the opening
/// tag's markup, ``TagParser/body`` and ``TagParser/clauses``. The node renders its bodies with
/// ``RenderContext/render(_:with:)`` as many times as it needs, each one counted against the render's limits, and
/// a body it renders as a loop's iterations with ``RenderContext/renderIteration(_:with:)``, which gives `break` and
/// `continue` the meaning they have in `for`.
///
/// ```swift
/// struct RepeatBlock: LiquidBlock {
///     static let name = "repeat"
///     static let clauseNames: Set<String> = ["else"]
///
///     struct Node: LiquidNode {
///         let count: LiquidExpression
///         let body: LiquidBody
///         let otherwise: LiquidBody?
///
///         func render(into context: inout RenderContext) throws {
///             guard case .int(let count) = try context.evaluate(self.count), count > 0 else {
///                 if let otherwise {
///                     try context.render(otherwise)
///                 }
///                 return
///             }
///             for index in 1...count {
///                 guard try context.renderIteration(body, with: ["index": .int(index)]) else { break }
///             }
///         }
///     }
///
///     static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
///         let count = try parser.parseExpression()
///         try parser.expectEnd()
///         guard parser.clauses.count <= 1 else {
///             throw parser.clauses[1].parser.syntaxError("repeat takes one else")
///         }
///         return Node(count: count, body: parser.body, otherwise: parser.clauses.first?.body)
///     }
/// }
/// ```
///
/// The end tag is `end` followed by the name; any markup after it is ignored. A tag in the body that is neither a
/// clause nor the end tag, and is not a tag the environment knows, is a syntax error.
public protocol LiquidBlock: LiquidTag {
    /// The names of the tags that divide the body, such as `else`. None by default.
    ///
    /// A clause name is a word that is not the name of a standard tag, except the standard clauses `else`, `elsif`
    /// and `when`, nor the name or end tag of a custom tag. The environment reads it once, when the block is
    /// registered.
    static var clauseNames: Set<String> { get }

    /// Whether the body is kept as written instead of being parsed, as `raw` keeps its body. `false` by default.
    ///
    /// A verbatim body runs from the opening tag to the first end tag, found as `raw` finds `endraw`: whatever is
    /// between them, Liquid markup included, is text, and blocks of the same name do not nest. The block reads it as
    /// ``TagParser/verbatimBody``, and ``TagParser/body`` holds it as one piece of text, or as no nodes when
    /// it is empty, which ``RenderContext/render(_:with:)`` writes as it is and template analysis treats as text. A
    /// verbatim block has no clauses, and, like `raw`, takes no level of ``LiquidLimits/maxParseDepth``. Inside
    /// `{% liquid %}`, where a tag cannot have a body of text, a verbatim block is never closed, as `raw` is not. The
    /// environment reads it once, when the block is registered.
    static var bodyIsVerbatim: Bool { get }
}

extension LiquidBlock {
    /// No clauses by default: the body runs from the opening tag to the end tag.
    public static var clauseNames: Set<String> { [] }

    /// A body parsed as Liquid by default.
    public static var bodyIsVerbatim: Bool { false }
}
