/// A clause of a ``LiquidBlock``, such as `{% else %}`, and the body that follows it up to the next clause or the
/// end tag.
public struct BlockClause {
    /// The clause's markup, to read with the same methods as the opening tag's.
    public var parser: TagParser
    /// The body after the clause.
    public let body: LiquidBody

    /// The clause's name, one of the block's ``LiquidBlock/clauseNames``.
    public var name: String {
        parser.name
    }
}
