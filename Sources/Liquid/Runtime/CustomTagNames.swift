/// Checks the names of the host's custom tags before an environment accepts them.
enum CustomTagNames {
    /// Names the parser handles itself, so a custom tag with one would never be reached.
    static let reserved: Set<String> = Set(TagKeyword.allCases.map(\.rawValue)).union([
        "raw", "endraw", "comment", "endcomment", "doc", "enddoc", "liquid",
    ])

    /// The tags by name, or an ``LiquidError/Kind/argument`` error naming the first tag whose name cannot be used.
    static func register(_ tags: [any LiquidTag.Type]) throws -> [String: any LiquidTag.Type] {
        var registered: [String: any LiquidTag.Type] = [:]
        for tag in tags {
            try validate(tag.name, registered: registered)
            registered[tag.name] = tag
        }
        return registered
    }

    private static func validate(_ name: String, registered: [String: any LiquidTag.Type]) throws {
        guard !name.isEmpty, name.utf8.allSatisfy(ASCII.isWord) else {
            throw argumentError("The custom tag name '\(name)' is not a word of letters, digits and underscores")
        }
        guard !reserved.contains(name) else {
            throw argumentError("The custom tag '\(name)' has the name of a standard tag")
        }
        guard registered[name] == nil else {
            throw argumentError("Two custom tags are named '\(name)'")
        }
    }

    private static func argumentError(_ message: String) -> LiquidError {
        LiquidError(kind: .argument, message: message, location: nil)
    }
}
