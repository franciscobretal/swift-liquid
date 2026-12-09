/// The filters that replace or remove part of a text. Patterns are plain text, never regular expressions, and are
/// found in linear time.
enum ReplaceFilters {
    static let all: [Filter] = [replace, replaceFirst, replaceLast, remove, removeFirst, removeLast]

    /// `replace` and `replace_first` read their replacement as Ruby's `gsub` and `sub` do; see
    /// ``RubyReplacement``.
    static let replace = FilterBuilder.make("replace", required: 1, optional: 1) { input, run in
        let replacement = RubyReplacement(try run.text(argument: 1))
        return .string(try replacingAll(run.text(input), run.text(argument: 0), replacement, run))
    }

    static let replaceFirst = FilterBuilder.make("replace_first", required: 1, optional: 1) { input, run in
        let replacement = RubyReplacement(try run.text(argument: 1))
        return .string(try replacingFirst(run.text(input), run.text(argument: 0), replacement, run))
    }

    static let replaceLast = FilterBuilder.make("replace_last", required: 2) { input, run in
        .string(try replacingLast(run.text(input), run.text(argument: 0), run.text(argument: 1), run))
    }

    static let remove = FilterBuilder.make("remove", required: 1) { input, run in
        .string(try replacingAll(run.text(input), run.text(argument: 0), RubyReplacement(""), run))
    }

    static let removeFirst = FilterBuilder.make("remove_first", required: 1) { input, run in
        .string(try replacingFirst(run.text(input), run.text(argument: 0), RubyReplacement(""), run))
    }

    static let removeLast = FilterBuilder.make("remove_last", required: 1) { input, run in
        .string(try replacingLast(run.text(input), run.text(argument: 0), "", run))
    }

    /// Ruby's `gsub` with a plain pattern. An empty pattern matches before every character and at the end.
    static func replacingAll(
        _ text: String, _ pattern: String, _ replacement: RubyReplacement, _ run: FilterRun
    ) throws -> String {
        let bytes = Array(text.utf8)
        guard !pattern.isEmpty else {
            return try interleaving(bytes, replacement, run)
        }
        let search = BytePattern(pattern)
        var builder = run.textBuilder()
        var copied = 0
        while let match = search.firstMatch(in: bytes, from: copied) {
            try builder.append(contentsOf: bytes[copied..<match])
            copied = match + search.needle.count
            try replacement.write(into: &builder, text: bytes, match: match..<copied, run)
        }
        try builder.append(contentsOf: bytes[copied...])
        return builder.string
    }

    /// Ruby's `sub` with a plain pattern.
    static func replacingFirst(
        _ text: String, _ pattern: String, _ replacement: RubyReplacement, _ run: FilterRun
    ) throws -> String {
        let bytes = Array(text.utf8)
        let search = BytePattern(pattern)
        guard let match = search.firstMatch(in: bytes) else {
            try run.check(bytes: bytes.count)
            return text
        }
        var builder = run.textBuilder()
        try builder.append(contentsOf: bytes[..<match])
        try replacement.write(into: &builder, text: bytes, match: match..<(match + search.needle.count), run)
        try builder.append(contentsOf: bytes[(match + search.needle.count)...])
        return builder.string
    }

    /// The text with the last occurrence of `pattern` replaced, as Shopify's `replace_last`.
    static func replacingLast(_ text: String, _ pattern: String, _ replacement: String, _ run: FilterRun) throws
        -> String
    {
        let bytes = Array(text.utf8)
        let search = BytePattern(pattern)
        guard let match = search.lastMatch(in: bytes) else {
            try run.check(bytes: bytes.count)
            return text
        }
        return try spliced(bytes, at: match, length: search.needle.count, replacement, run)
    }

    private static func spliced(
        _ bytes: [UInt8], at start: Int, length: Int, _ replacement: String, _ run: FilterRun
    ) throws -> String {
        var builder = run.textBuilder()
        try builder.append(contentsOf: bytes[..<start])
        try builder.append(replacement)
        try builder.append(contentsOf: bytes[(start + length)...])
        return builder.string
    }

    /// An empty pattern matches before every character and at the end.
    private static func interleaving(_ bytes: [UInt8], _ replacement: RubyReplacement, _ run: FilterRun) throws
        -> String
    {
        var builder = run.textBuilder()
        var start = 0
        for end in bytes.indices.dropFirst() where !UTF8.isContinuation(bytes[end]) {
            try replacement.write(into: &builder, text: bytes, match: start..<start, run)
            try builder.append(contentsOf: bytes[start..<end])
            start = end
        }
        if start < bytes.count {
            try replacement.write(into: &builder, text: bytes, match: start..<start, run)
            try builder.append(contentsOf: bytes[start...])
        }
        try replacement.write(into: &builder, text: bytes, match: bytes.count..<bytes.count, run)
        return builder.string
    }
}
