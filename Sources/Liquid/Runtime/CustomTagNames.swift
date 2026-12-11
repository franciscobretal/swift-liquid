/// Checks the names of the host's custom tags and blocks before an environment accepts them.
enum CustomTagNames {
    /// Names the parser handles itself, so a custom tag with one would never be reached.
    static let reserved: Set<String> = Set(TagKeyword.allCases.map(\.rawValue)).union([
        "raw", "endraw", "comment", "endcomment", "doc", "enddoc", "liquid",
    ])

    /// The standard clauses, which a custom block may use too.
    static let standardClauses: Set<String> = ["else", "elsif", "when"]

    /// The tags under their own ``LiquidTag/name``s, or an ``LiquidError/Kind/argument`` error naming the first name
    /// that cannot be used.
    static func register(_ tags: [any LiquidTag.Type]) throws -> CustomTags {
        try register(tags.map { (name: $0.name, tag: $0) })
    }

    /// The tags under the names they are given, checked in the order of the names, so that the error a clash
    /// reports does not depend on the order of a dictionary.
    static func register(named tags: [String: any LiquidTag.Type]) throws -> CustomTags {
        try register(tags.sorted { $0.key < $1.key }.map { (name: $0.key, tag: $0.value) })
    }

    /// The tags under the names given, or an ``LiquidError/Kind/argument`` error naming the first name that cannot
    /// be used: a tag's name, a block's end tag, or a block's clause.
    private static func register(_ tags: [(name: String, tag: any LiquidTag.Type)]) throws -> CustomTags {
        var registered = CustomTags()
        var taken: Set<String> = []
        for (name, tag) in tags {
            for used in [name] + endName(of: tag, registeredAs: name) {
                try validate(used, taken: taken)
                taken.insert(used)
            }
            registered.byName[name] = tag
        }
        for (name, tag) in tags {
            guard let block = tag as? any LiquidBlock.Type else {
                continue
            }
            try validateClauses(of: block, registeredAs: name, taken: taken)
            registered.clauseNames[name] = block.clauseNames
            if block.bodyIsVerbatim {
                registered.verbatimBlocks.add(VerbatimBlockEntry(name: name, block: block))
            }
        }
        return registered
    }

    private static func endName(of tag: any LiquidTag.Type, registeredAs name: String) -> [String] {
        tag is any LiquidBlock.Type ? ["end" + name] : []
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

    private static func validateClauses(of block: any LiquidBlock.Type, registeredAs name: String, taken: Set<String>)
        throws
    {
        guard !block.bodyIsVerbatim || block.clauseNames.isEmpty else {
            throw argumentError("The block '\(name)' keeps its body as written, so it cannot have clauses")
        }
        for clause in block.clauseNames.sorted() {
            try validateWord(clause, "clause name")
            guard standardClauses.contains(clause) || !reserved.contains(clause) else {
                throw argumentError("The clause '\(clause)' of '\(name)' has the name of a standard tag")
            }
            guard !taken.contains(clause) else {
                throw argumentError("The clause '\(clause)' of '\(name)' has the name of a custom tag")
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
