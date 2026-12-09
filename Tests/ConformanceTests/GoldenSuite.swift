/// The Golden Liquid file: `{"description": …, "tests": [GoldenCase]}`.
struct GoldenSuite: Decodable {
    let tests: [GoldenCase]
}
