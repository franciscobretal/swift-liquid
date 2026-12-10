/// The stage at which a template fails: parsing it or rendering it.
enum GoldenStage: String, Decodable, Sendable {
    case parse
    case render
}
