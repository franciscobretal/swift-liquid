/// A custom tag the host adds to an ``Environment``.
///
/// The parser calls ``parse(markup:location:environment:)`` with the text after the tag's name and keeps the node
/// it returns in the template's syntax tree. Custom tags without a body are supported now, and render nothing; blocks
/// and rendering arrive with the extension API.
///
/// Register tags with ``Environment/init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)``. Throw a
/// ``LiquidError`` carrying the `location` you were given when the markup is invalid, so the error points at the
/// tag.
public protocol LiquidTag: Sendable {
    /// The name the tag is written with, as in `{% name markup %}`.
    static var name: String { get }

    /// Parses one occurrence of the tag.
    ///
    /// - Parameters:
    ///   - markup: The text between the tag's name and `%}`.
    ///   - location: Where the tag starts.
    ///   - environment: The environment the template is parsed with.
    /// - Returns: The node that renders this occurrence.
    /// - Throws: ``LiquidError`` when the markup is invalid.
    static func parse(markup: String, location: TemplateLocation, environment: Environment) throws -> any LiquidNode
}
