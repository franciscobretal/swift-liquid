import Liquid

/// The partials a Golden Liquid test carries, served by name.
struct GoldenPartials: PartialSource {
    let sources: [String: String]

    func partial(named name: String) throws -> PartialContent? {
        sources[name].map(PartialContent.source)
    }
}
