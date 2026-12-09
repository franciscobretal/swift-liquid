/// An error raised while parsing or rendering a template, with what went wrong and where.
///
/// Its `description` joins the three parts: `Liquid syntax error (docs/page:3:5): 'if' tag was never closed`.
/// Match on ``kind`` to decide what to do, and show ``location`` to the person who wrote the template.
///
/// Where Shopify Liquid reports the same problem, ``message`` uses Shopify's wording, so hosts and users who know
/// Shopify's messages recognise them; that wording is kept stable as a contract. Other messages may be reworded in
/// any release: match on ``kind`` and ``location`` rather than on their text.
public struct LiquidError: Error, Sendable, Hashable {
    /// The category of the error.
    public let kind: Kind
    /// A human-readable explanation.
    public let message: String
    /// Where in the template the error was found, when it is known.
    public let location: TemplateLocation?

    /// Creates an error, such as one a custom tag throws for markup it cannot parse.
    ///
    /// - Parameters:
    ///   - kind: The category of the error.
    ///   - message: A human-readable explanation.
    ///   - location: Where in the template the error was found, or `nil` when it concerns the template as a whole.
    public init(kind: Kind, message: String, location: TemplateLocation?) {
        self.kind = kind
        self.message = message
        self.location = location
    }
}

extension LiquidError: CustomStringConvertible {
    /// The message, prefixed with its location when there is one.
    public var description: String {
        guard let location else {
            return "Liquid \(kind) error: \(message)"
        }
        return "Liquid \(kind) error (\(location)): \(message)"
    }
}
