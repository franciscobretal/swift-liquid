/// The filters that change the case of text, join it and trim it.
enum StringFilters {
    static let all: [Filter] = [
        downcase, upcase, capitalize, append, prepend, strip, lstrip, rstrip, stripNewlines, squish,
    ]

    /// `downcase`, `upcase` and `capitalize` keep safe HTML safe only when it is all ASCII: changing the case of
    /// ASCII letters adds no markup, and the entities escaping writes (`&amp;`, `&lt;`, `&gt;`, `&quot;`, `&#39;`)
    /// mean the same in either case. Unicode case mapping can turn other characters into ASCII letters (`ſ` into
    /// `S`, `K` into `k`), so `<ſcript>` would become `<SCRIPT>`; such text comes back plain.
    static let downcase = FilterBuilder.make("downcase") { input, run in
        keepingASCIISafety(of: input, try CaseMapping.lowercased(run.text(input), run))
    }

    static let upcase = FilterBuilder.make("upcase") { input, run in
        keepingASCIISafety(of: input, try CaseMapping.uppercased(run.text(input), run))
    }

    static let capitalize = FilterBuilder.make("capitalize") { input, run in
        keepingASCIISafety(of: input, try CaseMapping.capitalized(run.text(input), run))
    }

    private static func keepingASCIISafety(of input: LiquidValue, _ text: String) -> LiquidValue {
        guard text.utf8.allSatisfy({ $0 < 0x80 }), case .safe(let original) = input.resolvedForOutput,
            original.utf8.allSatisfy({ $0 < 0x80 })
        else {
            return .string(text)
        }
        return .safe(text)
    }

    static let append = FilterBuilder.make("append", required: 1) { input, run in
        try assembled([input, run.argument(0) ?? .null], run)
    }

    static let prepend = FilterBuilder.make("prepend", required: 1) { input, run in
        try assembled([run.argument(0) ?? .null, input], run)
    }

    /// `pieces` joined, with their HTML safety treated as ``HTMLAssembly`` describes.
    static func assembled(_ pieces: [LiquidValue], _ run: FilterRun) throws -> LiquidValue {
        let assembly = HTMLAssembly(pieces, run)
        var builder = run.textBuilder()
        for piece in pieces {
            try assembly.append(piece, to: &builder)
        }
        return assembly.result(builder)
    }

    static let strip = FilterBuilder.make("strip") { input, run in
        try trimmed(input, run) { TextScanning.trimmed($0, TextScanning.isStrippable) }
    }

    static let lstrip = FilterBuilder.make("lstrip") { input, run in
        try trimmed(input, run) { TextScanning.trimmedStart($0, TextScanning.isStrippable) }
    }

    static let rstrip = FilterBuilder.make("rstrip") { input, run in
        try trimmed(input, run) { TextScanning.trimmedEnd($0, TextScanning.isStrippable) }
    }

    /// `strip_newlines` returns plain text even from safe HTML: joining lines can join `<scr` and `ipt>`.
    static let stripNewlines = FilterBuilder.make("strip_newlines") { input, run in
        let bytes = Array(try run.text(input).utf8)
        var kept: [UInt8] = []
        kept.reserveCapacity(bytes.count)
        for (index, byte) in bytes.enumerated() where !isLineBreak(bytes, at: index) {
            kept.append(byte)
        }
        try run.check(bytes: kept.count)
        return .string(TextScanning.text(kept))
    }

    static let squish = FilterBuilder.make("squish") { input, run in
        guard input != .null else {
            return .null
        }
        let bytes = TextScanning.trimmed(Array(try run.text(input).utf8)[...], TextScanning.isStrippable)
        var squished: [UInt8] = []
        squished.reserveCapacity(bytes.count)
        for byte in bytes {
            guard ASCII.isWhitespace(byte) else {
                squished.append(byte)
                continue
            }
            if squished.last != 0x20 {
                squished.append(0x20)
            }
        }
        try run.check(bytes: squished.count)
        return .string(TextScanning.text(squished))
    }

    /// Whether the byte at `index` is a line feed, or a carriage return just before one: Ruby's `/\r?\n/`.
    static func isLineBreak(_ bytes: [UInt8], at index: Int) -> Bool {
        let byte = bytes[index]
        return byte == 0x0A || (byte == 0x0D && index + 1 < bytes.count && bytes[index + 1] == 0x0A)
    }

    /// `text` as safe HTML when `input` was, otherwise as plain text: for filters that only change the case of
    /// letters or remove characters HTML treats as whitespace, which cannot add markup to safe HTML or end what it
    /// has escaped.
    static func keepingSafety(of input: LiquidValue, _ text: String) -> LiquidValue {
        guard case .safe = input else {
            return .string(text)
        }
        return .safe(text)
    }

    private static func trimmed(
        _ input: LiquidValue, _ run: FilterRun, _ trim: (ArraySlice<UInt8>) -> ArraySlice<UInt8>
    ) throws -> LiquidValue {
        let kept = trim(Array(try run.text(input).utf8)[...])
        try run.check(bytes: kept.count)
        return keepingSafety(of: input, TextScanning.text(kept))
    }
}
