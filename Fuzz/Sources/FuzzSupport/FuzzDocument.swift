/// A fuzzer's document cut into a template and its partials at each `\u{1}`.
public struct FuzzDocument {
    /// The template.
    public let template: String
    /// The partials, in order.
    public let partials: [String]

    /// `text` cut at each `\u{1}`: the first piece is the template, the rest, up to eight, the partials.
    public init(_ text: String) {
        let pieces = text.split(separator: "\u{1}", omittingEmptySubsequences: false).map(String.init)
        template = pieces.first ?? ""
        partials = Array(pieces.dropFirst().prefix(8))
    }
}
