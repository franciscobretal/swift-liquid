import Liquid

/// One case of a conformance suite, as it runs here: a template, the data and partials it renders with, the syntax
/// mode Shopify parses it in, and what Shopify does with it.
struct ConformanceCase: Sendable {
    let name: String
    let template: String
    /// The globals the template renders with. Objects nested in them keep the suite's key order, as Ruby's hashes do.
    let data: [String: LiquidValue]
    /// Where `render` and `include` find the partials the case carries.
    let partials: any PartialSource
    let syntax: SyntaxMode
    /// The moment date filters treat as now, in seconds since the Unix epoch.
    let now: Double
    let expectation: ConformanceExpectation
}
