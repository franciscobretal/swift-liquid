/// A conformance case this library does not pass, and why.
struct SkippedCase: Decodable {
    let suite: ConformanceSuite
    let name: String
    /// Where the case goes wrong here: the stage that throws, or `nil` when the template renders, with output other
    /// than Shopify's or where Shopify raises an error.
    let fails: FailureStage?
    let reason: String
}
