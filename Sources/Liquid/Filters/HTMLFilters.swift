/// The filters that produce or remove HTML.
///
/// `escape`, `h` and `escape_once` return ``LiquidValue/safe(_:)``: their result is HTML-safe whatever the input.
/// `newline_to_br` keeps a safe input safe and returns plain text otherwise, so with ``OutputEscaping/html`` its
/// `<br />` tags are shown escaped unless the text was escaped first (`text | escape | newline_to_br`).
/// `strip_html` returns plain text: removing tags does not make text safe.
enum HTMLFilters {
    static let all: [Filter] = [escape, FilterBuilder.alias("h", of: escape), escapeOnce, stripHTML, newlineToBR]

    static let escape = FilterBuilder.make("escape") { input, run in
        guard input != .null else {
            return .null
        }
        return .safe(try escaped(run.text(input), run))
    }

    /// `text` escaped as ``appendEscaped(_:to:)`` escapes each byte. The length is counted first and checked once;
    /// text with nothing to escape is returned as it is. Escaped text is never shorter than the text, so text that
    /// does not fit as it is, is refused before its bytes are copied to be read.
    private static func escaped(_ text: String, _ run: FilterRun) throws -> String {
        try run.check(bytes: text.utf8.count)
        guard text.utf8.count > TextScanning.shortText else {
            return try escapedShort(text, run)
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(text.utf8.count + HTMLEscaping.gatheringRoom)
        bytes.append(contentsOf: text.utf8)
        let length = HTMLEscaping.escapedLength(of: bytes)
        try run.check(bytes: length)
        guard length != bytes.count else {
            return text
        }
        var escaped = ""
        escaped.reserveCapacity(length)
        HTMLEscaping.append(text, whoseBytesAre: &bytes, escapedTo: &escaped)
        return escaped
    }

    /// ``escaped(_:_:)`` for short text, read from the string itself.
    private static func escapedShort(_ text: String, _ run: FilterRun) throws -> String {
        let length = HTMLEscaping.escapedLength(of: text.utf8)
        try run.check(bytes: length)
        guard length != text.utf8.count else {
            return text
        }
        var escaped = ""
        escaped.reserveCapacity(length)
        HTMLEscaping.append(text.utf8, escapedTo: &escaped)
        return escaped
    }

    static let escapeOnce = FilterBuilder.make("escape_once") { input, run in
        let bytes = Array(try run.text(input).utf8)
        var builder = run.textBuilder()
        for (index, byte) in bytes.enumerated() {
            guard byte != UInt8(ascii: "&") || !startsEntity(bytes, after: index) else {
                try builder.append(byte: byte)
                continue
            }
            try appendEscaped(byte, to: &builder)
        }
        return .safe(builder.string)
    }

    /// The bytes of work `strip_html` does on any text, however short, for the arrays its passes build.
    private static let strippingOverhead = 32

    static let stripHTML = FilterBuilder.make("strip_html") { input, run in
        let source = try run.text(input)
        // Two passes over a copy of the text, and a few arrays even for an empty string.
        try run.chargeWork(bytes: source.utf8.count + Self.strippingOverhead, bytesPerPoint: 8)
        let withoutBlocks = HTMLStripper.removingBlocks(Array(source.utf8))
        let text = HTMLStripper.removingTags(withoutBlocks)
        try run.check(bytes: text.count)
        return .string(TextScanning.text(text))
    }

    /// `newline_to_br`'s `<br />` tags are safe HTML. When the render escapes output as HTML, plain input is escaped
    /// around them and the result is safe; otherwise the result is as safe as the input, as ``HTMLAssembly`` treats
    /// pieces.
    static let newlineToBR = FilterBuilder.make("newline_to_br") { input, run in
        let bytes = Array(try run.text(input).utf8)
        let escapesInput = run.context.outputEscaping == .html && !HTMLAssembly.isSafe(input)
        var builder = run.textBuilder()
        for (index, byte) in bytes.enumerated() {
            if StringFilters.isLineBreak(bytes, at: index) {
                try builder.append(byte == 0x0A ? "<br />\n" : "")
            } else if escapesInput {
                try appendEscaped(byte, to: &builder)
            } else {
                try builder.append(byte: byte)
            }
        }
        return escapesInput ? .safe(builder.string) : StringFilters.keepingSafety(of: input, builder.string)
    }

    /// Appends `byte`, or its entity when HTML gives it a meaning, as output escaping writes it: Ruby's
    /// `CGI.escapeHTML`.
    static func appendEscaped(_ byte: UInt8, to builder: inout FilterTextBuilder) throws {
        let replacement = HTMLEscaping.replacement(for: byte)
        guard replacement.isEmpty else {
            try builder.append(replacement)
            return
        }
        try builder.append(byte: byte)
    }

    /// Whether the `&` at `index` starts an entity Shopify leaves alone: `&name;` or `&#digits;`.
    private static func startsEntity(_ bytes: [UInt8], after index: Int) -> Bool {
        var position = index + 1
        let numeric = position < bytes.count && bytes[position] == UInt8(ascii: "#")
        if numeric {
            position += 1
        }
        let start = position
        while position < bytes.count,
            numeric ? ASCII.isDigit(bytes[position]) : ASCII.isLetter(bytes[position])
        {
            position += 1
        }
        return position > start && position < bytes.count && bytes[position] == UInt8(ascii: ";")
    }
}
