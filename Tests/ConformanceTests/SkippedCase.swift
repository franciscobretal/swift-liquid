/// A Golden Liquid test this library does not pass, and why.
struct SkippedCase: Decodable {
    let name: String
    /// Where the test goes wrong here: the stage that throws, or `nil` when the template renders, with output other
    /// than Shopify's or where Shopify raises an error.
    let fails: GoldenStage?
    let reason: String
}
