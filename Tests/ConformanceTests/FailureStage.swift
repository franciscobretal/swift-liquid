/// The stage at which a template fails: parsing it or rendering it.
enum FailureStage: String, Decodable, Sendable {
    case parse
    case render
}
