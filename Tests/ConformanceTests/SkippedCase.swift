/// A Golden Liquid test this library does not pass at parse time, and why.
struct SkippedCase: Decodable {
    let name: String
    let reason: String
}
