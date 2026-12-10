/// Unicode case mapping of text within a filter's limit. Mapping can lengthen text (`ß` upcases to `SS`), so the
/// result is built through a ``FilterTextBuilder`` rather than by `uppercased()`.
enum CaseMapping {
    /// `text` in lower case.
    static func lowercased(_ text: String, _ run: FilterRun) throws -> String {
        try mapped(text.unicodeScalars[...], run, ascii: ASCII.lowercased) {
            $0.properties.lowercaseMapping
        }
    }

    /// `text` in upper case.
    static func uppercased(_ text: String, _ run: FilterRun) throws -> String {
        try mapped(text.unicodeScalars[...], run, ascii: ASCII.uppercased) {
            $0.properties.uppercaseMapping
        }
    }

    /// `text` with its first character in title case and the rest in lower case, as Ruby's `capitalize`.
    static func capitalized(_ text: String, _ run: FilterRun) throws -> String {
        guard let first = text.unicodeScalars.first else {
            return text
        }
        // Splitting off the first character copies the rest.
        try run.chargeWork(bytes: text.utf8.count, bytesPerPoint: 8)
        let rest = try lowercased(String(String.UnicodeScalarView(text.unicodeScalars.dropFirst())), run)
        let title = first.properties.titlecaseMapping
        _ = try run.total(title.utf8.count, rest.utf8.count)
        return title + rest
    }

    private static func mapped(
        _ scalars: Substring.UnicodeScalarView, _ run: FilterRun, ascii: (UInt8) -> UInt8,
        _ mapping: (Unicode.Scalar) -> String
    ) throws -> String {
        let count = scalars.count
        guard scalars.allSatisfy(\.isASCII) else {
            // Looking a scalar's mapping up costs about a node for every four.
            try run.chargeWork(bytes: count, bytesPerPoint: 4)
            return try mappedMixed(scalars, run, ascii: ascii, mapping)
        }
        try run.chargeWork(bytes: count, bytesPerPoint: LiquidValue.textBytesPerPoint)
        try run.check(bytes: count)
        return String(decoding: scalars.map { ascii(UInt8(truncatingIfNeeded: $0.value)) }, as: UTF8.self)
    }

    private static func mappedMixed(
        _ scalars: Substring.UnicodeScalarView, _ run: FilterRun, ascii: (UInt8) -> UInt8,
        _ mapping: (Unicode.Scalar) -> String
    ) throws -> String {
        var builder = run.textBuilder()
        for scalar in scalars {
            guard scalar.isASCII else {
                try builder.append(mapping(scalar))
                continue
            }
            try builder.append(byte: ascii(UInt8(truncatingIfNeeded: scalar.value)))
        }
        return builder.string
    }
}
