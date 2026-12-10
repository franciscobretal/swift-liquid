/// Checks the names of the host's custom tags and blocks before an environment accepts them.
enum CustomTagNames {
    /// Names the parser handles itself, so a custom tag with one would never be reached.
    static let reserved: Set<String> = Set(TagKeyword.allCases.map(\.rawValue)).union([
        "raw", "endraw", "comment", "endcomment", "doc", "enddoc", "liquid",
    ])

    /// The standard clauses, which a custom block may use too.
    static let standardClauses: Set<String> = ["else", "elsif", "when"]

    /// The tags by name, or an ``LiquidError/Kind/argument`` error naming the first name that cannot be used: a tag's
    /// name, a block's end tag, or a block's clause.
    static func register(_ tags: [any LiquidTag.Type]) throws -> [String: any LiquidTag.Type] {
        var registered: [String: any LiquidTag.Type] = [:]
        var taken: Set<String> = []
        for tag in tags {
            for name in [tag.name] + endName(of: tag) {
                try validate(name, taken: taken)
                taken.insert(name)
            }
            registered[tag.name] = tag
        }
        for case let block as any LiquidBlock.Type in tags {
            try validateClauses(of: block, taken: taken)
        }
        return registered
    }

    /// The clauses of each block in `tags`, by the block's name, once ``register(_:)`` has accepted them.
    static func clauseNames(of tags: [any LiquidTag.Type]) -> [String: Set<String>] {
        var clauses: [String: Set<String>] = [:]
        for case let block as any LiquidBlock.Type in tags {
            clauses[block.name] = block.clauseNames
        }
        return clauses
    }

    private static func endName(of tag: any LiquidTag.Type) -> [String] {
        tag is any LiquidBlock.Type ? ["end" + tag.name] : []
    }

    private static func validate(_ name: String, taken: Set<String>) throws {
        try validateWord(name, "custom tag name")
        guard !reserved.contains(name) else {
            throw argumentError("The custom tag '\(name)' has the name of a standard tag")
        }
        guard !taken.contains(name) else {
            throw argumentError("Two custom tags are named '\(name)'")
        }
    }

    private static func validateClauses(of block: any LiquidBlock.Type, taken: Set<String>) throws {
        for clause in block.clauseNames.sorted() {
            try validateWord(clause, "clause name")
            guard standardClauses.contains(clause) || !reserved.contains(clause) else {
                throw argumentError("The clause '\(clause)' of '\(block.name)' has the name of a standard tag")
            }
            guard !taken.contains(clause) else {
                throw argumentError("The clause '\(clause)' of '\(block.name)' has the name of a custom tag")
            }
        }
    }

    private static func validateWord(_ name: String, _ what: String) throws {
        guard !name.isEmpty, name.utf8.allSatisfy(ASCII.isWord) else {
            throw argumentError("The \(what) '\(name)' is not a word of letters, digits and underscores")
        }
    }

    private static func argumentError(_ message: String) -> LiquidError {
        LiquidError(kind: .argument, message: message, location: nil)
    }
}
