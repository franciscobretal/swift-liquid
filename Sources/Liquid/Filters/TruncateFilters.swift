/// The filters that shorten text: `truncate`, `truncatewords` and `slice`. Lengths count Unicode scalars, as Ruby
/// counts characters.
enum TruncateFilters {
    static let all: [Filter] = [truncate, truncatewords, slice]

    static let truncate = FilterBuilder.make("truncate", optional: 2) { input, run in
        guard input != .null else {
            return .null
        }
        let length = try FilterNumber.rubyInteger(run.argument(0) ?? .int(50))
        let ending = try run.text(argument: 1, default: "...")
        return .string(try truncated(run.text(input), to: length, ending: ending, run))
    }

    static let truncatewords = FilterBuilder.make("truncatewords", optional: 2) { input, run in
        guard input != .null else {
            return .null
        }
        let count = max(1, try FilterNumber.rubyInteger(run.argument(0) ?? .int(15)))
        let text = try run.text(input)
        let bytes = Array(text.utf8)
        guard hasMoreWords(than: count, bytes) else {
            try run.check(bytes: bytes.count)
            return .string(text)
        }
        let ending = try run.text(argument: 1, default: "...")
        var builder = run.textBuilder()
        var written = 0
        try SplitFilter.forEachWord(in: bytes) { word in
            try builder.append(contentsOf: written == 0 ? [] : [0x20])
            try builder.append(contentsOf: word)
            written += 1
            return written < count
        }
        try builder.append(ending)
        return .string(builder.string)
    }

    /// Whether `bytes` holds more than `count` words, found by counting no further than one past it.
    private static func hasMoreWords(than count: Int, _ bytes: [UInt8]) -> Bool {
        var seen = 0
        SplitFilter.forEachWord(in: bytes) { _ in
            seen += 1
            return seen <= count
        }
        return seen > count
    }

    static let slice = FilterBuilder.make("slice", required: 1, optional: 1) { input, run in
        let offset = try FilterNumber.rubyInteger(run.argument(0) ?? .null)
        let length = try run.argument(1).flatMap { $0 == .null ? nil : try FilterNumber.rubyInteger($0) } ?? 1
        guard case .array(let elements) = input else {
            return .string(try slicedText(run.text(input), offset: offset, length: length, run))
        }
        let range = sliceRange(count: elements.count, offset: offset, length: length) ?? 0..<0
        try run.check(elements: range.count)
        return .array(Array(elements[range]))
    }

    /// The characters of `text` that `slice` takes, found by walking the text rather than copying its scalars.
    private static func slicedText(_ text: String, offset: Int, length: Int, _ run: FilterRun) throws -> String {
        let scalars = text.unicodeScalars
        guard let range = sliceRange(count: LiquidValue.scalarCount(text), offset: offset, length: length) else {
            return ""
        }
        let start = scalars.index(scalars.startIndex, offsetBy: range.lowerBound)
        let end = scalars.index(start, offsetBy: range.count)
        try run.check(bytes: text.utf8.distance(from: start, to: end))
        return String(scalars[start..<end])
    }

    /// The positions Ruby's `slice(offset, length)` takes from a sequence of `count` elements, or `nil` when it
    /// returns `nil`: a negative offset counts from the end; an offset past the end or a negative length takes none.
    static func sliceRange(count: Int, offset: Int, length: Int) -> Range<Int>? {
        let start = offset < 0 ? count + offset : offset
        guard start >= 0, start <= count, length >= 0 else {
            return nil
        }
        let end = start > count - length ? count : start + length
        return start..<end
    }

    private static func truncated(_ text: String, to length: Int, ending: String, _ run: FilterRun) throws
        -> String
    {
        let scalars = text.unicodeScalars
        guard LiquidValue.scalarCount(text) > length else {
            try run.check(bytes: text.utf8.count)
            return text
        }
        let endingLength = LiquidValue.scalarCount(ending)
        let kept = length > endingLength ? length - endingLength : 0
        var builder = run.textBuilder()
        try builder.append(contentsOf: String(String.UnicodeScalarView(scalars.prefix(kept))).utf8)
        try builder.append(ending)
        return builder.string
    }
}
