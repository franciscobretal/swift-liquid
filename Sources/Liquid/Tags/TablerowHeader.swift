/// What the markup of a `tablerow` tag declares.
struct TablerowHeader {
    let variable: String
    let collection: Expression
    var columns: Expression?
    var limit: Expression?
    var offset: Expression?

    /// Records `name: value` and returns whether `name` is an attribute `tablerow` knows: `cols`, `limit` or
    /// `offset`.
    mutating func set(_ name: Range<Int>, to value: Expression, in context: ParseContext) -> Bool {
        if context.matches(name, Keyword.cols) {
            columns = value
        } else if context.matches(name, Keyword.limit) {
            limit = value
        } else if context.matches(name, Keyword.offset) {
            offset = value
        } else {
            return false
        }
        return true
    }
}
