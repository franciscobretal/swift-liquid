/// One test of the Golden Liquid suite, reduced to what a parse-only run reads.
struct GoldenCase: Decodable, Sendable {
    let name: String
    let template: String
    let invalid: Bool?
    let tags: [String]?

    var expectsError: Bool {
        invalid ?? false
    }

    var isStrict: Bool {
        tags?.contains("strict") ?? false
    }

    var isStrict2: Bool {
        tags?.contains("strict2") ?? false
    }
}
