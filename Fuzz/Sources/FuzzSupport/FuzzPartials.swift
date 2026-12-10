import Liquid

/// Partials cut from the fuzzer's input: every name finds one of them, chosen by a hash of the name, so a template
/// reaches partials whatever names it uses, and partials reach each other and themselves.
public struct FuzzPartials: PartialSource {
    /// The partials' sources.
    public let sources: [String]

    /// Partials with `sources`; with none, every name is missing.
    public init(_ sources: [String]) {
        self.sources = sources
    }

    /// The source chosen for `name`, `nil` for one name in eight, and an error for another.
    public func partial(named name: String) throws -> PartialContent? {
        let hash = HostileData.stableHash(name, 0x9A27)
        guard !sources.isEmpty, hash % 8 != 0 else {
            return nil
        }
        guard hash % 8 != 1 else {
            throw PartialFailure()
        }
        return .source(sources[Int(hash % UInt64(sources.count))])
    }

    /// The error a partial source throws for some names.
    struct PartialFailure: Error {}
}
