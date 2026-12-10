/// Turns byte offsets of one template into lines and columns, for analysis, which may visit a template many times.
///
/// It reads the template's own `String` without copying it, and keeps no table of lines: it scans forward from the
/// last location it resolved, and remembers where every 256th byte is, so that going back costs at most 256 bytes
/// of scanning. Its memory is a tenth of the source, and resolving locations in source order costs one pass.
struct SourceLocator {
    private struct Position {
        var offset: Int
        var line: Int
        var column: Int
    }

    /// The bytes between two remembered positions.
    private static let stride = 256

    private let utf8: String.UTF8View
    private let templateName: String
    /// The position of every multiple of ``stride`` scanned so far.
    private var checkpoints = [Position(offset: 0, line: 1, column: 1)]
    private var last = Position(offset: 0, line: 1, column: 1)

    init(source: String, templateName: String) {
        var source = source
        // Native UTF-8 storage makes moving by an offset constant time; a bridged string is copied once.
        source.makeContiguousUTF8()
        utf8 = source.utf8
        self.templateName = templateName
    }

    /// The number of bytes in the source.
    var byteCount: Int {
        utf8.count
    }

    mutating func location(at offset: Int) -> TemplateLocation {
        let offset = min(max(offset, 0), utf8.count)
        let start = offset >= last.offset ? last : checkpoints[min(offset / Self.stride, checkpoints.count - 1)]
        last = scan(from: start, to: offset)
        return TemplateLocation(templateName: templateName, line: last.line, column: last.column, offset: offset)
    }

    /// The position of `offset`, counting lines and characters from `start`, and remembering checkpoints passed for
    /// the first time.
    private mutating func scan(from start: Position, to offset: Int) -> Position {
        var position = start
        var index = utf8.index(utf8.startIndex, offsetBy: position.offset)
        while position.offset < offset {
            advance(&position, over: utf8[index])
            index = utf8.index(after: index)
            remember(position)
        }
        return position
    }

    private func advance(_ position: inout Position, over byte: UInt8) {
        position.offset += 1
        if byte == ASCII.newline {
            position.line += 1
            position.column = 1
        } else if !ASCII.isContinuation(byte) {
            position.column += 1
        }
    }

    private mutating func remember(_ position: Position) {
        if position.offset == checkpoints.count * Self.stride {
            checkpoints.append(position)
        }
    }
}
