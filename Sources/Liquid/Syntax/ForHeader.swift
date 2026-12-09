/// What the markup of a `for` tag declares.
struct ForHeader {
    let variable: String
    let collection: Expression
    let limit: Expression?
    let offset: ForOffset?
    let reversed: Bool
    /// The key `offset: continue` resumes from: the variable and the collection as written, as Shopify keys it.
    let continueKey: String

    init(
        variable: String, collection: Expression, collectionText: String, limit: Expression?, offset: ForOffset?,
        reversed: Bool
    ) {
        self.variable = variable
        self.collection = collection
        self.limit = limit
        self.offset = offset
        self.reversed = reversed
        continueKey = "\(variable)-\(collectionText)"
    }
}
