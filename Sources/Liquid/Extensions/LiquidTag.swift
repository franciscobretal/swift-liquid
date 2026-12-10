/// A custom tag the host adds to an ``Environment``, such as `{% shout product.title %}`.
///
/// The parser calls ``parse(_:)`` for each occurrence of the tag, with a ``TagParser`` over the text after the tag's
/// name, and keeps the ``LiquidNode`` it returns in the template's syntax tree. The node renders each time the
/// template does.
///
/// ```swift
/// struct ShoutTag: LiquidTag {
///     static let name = "shout"
///
///     static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
///         ShoutNode(value: try parser.parseFilteredExpressionToEnd())
///     }
/// }
/// ```
///
/// A tag with a body, closed by an end tag, conforms to ``LiquidBlock``. Register both kinds with
/// ``Environment/init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)``, which rejects a
/// name that is already taken. <doc:Extending> has the details.
public protocol LiquidTag: Sendable {
    /// The name the tag is written with, as in `{% name markup %}`: a word of letters, digits and underscores.
    static var name: String { get }

    /// Parses one occurrence of the tag.
    ///
    /// Read the markup with `parser`, which follows the environment's ``SyntaxMode`` and limits and throws errors
    /// located in the template. For your own errors, throw ``TagParser/syntaxError(_:)``; a ``LiquidError`` without
    /// a location gets the tag's, and any other error becomes a ``LiquidError/Kind/syntax`` error at the tag.
    ///
    /// - Parameter parser: The markup of the tag and, for a ``LiquidBlock``, its body and clauses.
    /// - Returns: The node that renders this occurrence.
    /// - Throws: ``LiquidError`` when the markup is invalid.
    static func parse(_ parser: inout TagParser) throws -> any LiquidNode
}
