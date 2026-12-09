/// Removes HTML as Shopify's `strip_html` does, without regular expressions and in linear time: first
/// `<script…</script>`, `<!--…-->` and `<style…</style>` blocks, then every `<…>` tag.
///
/// Each search for a closing delimiter resumes where the previous one for that delimiter stopped, so text with many
/// unclosed `<` or `<script` never makes the work quadratic.
enum HTMLStripper {
    private static let blocks: [(open: [UInt8], close: [UInt8])] = [
        (Array("<script".utf8), Array("</script>".utf8)),
        (Array("<!--".utf8), Array("-->".utf8)),
        (Array("<style".utf8), Array("</style>".utf8)),
    ]

    /// `bytes` without script, comment and style blocks.
    static func removingBlocks(_ bytes: [UInt8]) -> [UInt8] {
        var finders = blocks.map { ForwardFinder(BytePattern(bytes: $0.close)) }
        var kept: [UInt8] = []
        kept.reserveCapacity(bytes.count)
        var position = 0
        while position < bytes.count {
            guard bytes[position] == UInt8(ascii: "<"), let end = blockEnd(bytes, at: position, &finders) else {
                kept.append(bytes[position])
                position += 1
                continue
            }
            position = end
        }
        return kept
    }

    /// `bytes` without `<…>` tags.
    static func removingTags(_ bytes: [UInt8]) -> [UInt8] {
        var finder = ForwardFinder(BytePattern(bytes: [UInt8(ascii: ">")]))
        var kept: [UInt8] = []
        kept.reserveCapacity(bytes.count)
        var position = 0
        while position < bytes.count {
            guard bytes[position] == UInt8(ascii: "<"), let close = finder.next(in: bytes, from: position + 1) else {
                kept.append(bytes[position])
                position += 1
                continue
            }
            position = close + 1
        }
        return kept
    }

    /// Where the block starting at `position` ends, or `nil` when none starts there or it is never closed.
    private static func blockEnd(_ bytes: [UInt8], at position: Int, _ finders: inout [ForwardFinder]) -> Int? {
        for (index, block) in blocks.enumerated() where hasPrefix(bytes, block.open, at: position) {
            if let close = finders[index].next(in: bytes, from: position + block.open.count) {
                return close + block.close.count
            }
        }
        return nil
    }

    private static func hasPrefix(_ bytes: [UInt8], _ prefix: [UInt8], at position: Int) -> Bool {
        position + prefix.count <= bytes.count && bytes[position..<(position + prefix.count)].elementsEqual(prefix)
    }
}
