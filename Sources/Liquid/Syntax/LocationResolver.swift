/// Turns byte offsets into lines and columns.
///
/// The table of line starts is built the first time a location is asked for, so a parse that reports nothing never
/// builds it. Lines are found by binary search. Columns are counted from the start of the line, or from the last
/// location resolved on the same line when that is nearer, before or after it, so resolving locations in source
/// order, or each near the one before, costs one pass over the source in total, however long its lines.
struct LocationResolver {
    private let source: [UInt8]
    private let templateName: String
    private var lineStarts: [Int] = []
    private var last = (offset: 0, column: 1, lineStart: 0)

    init(source: [UInt8], templateName: String) {
        self.source = source
        self.templateName = templateName
    }

    mutating func location(at offset: Int) -> TemplateLocation {
        let offset = min(max(offset, 0), source.count)
        if lineStarts.isEmpty {
            lineStarts = [0] + source.indices.filter { source[$0] == ASCII.newline }.map { $0 + 1 }
        }
        let line = lineIndex(containing: offset)
        let column = column(at: offset, lineStart: lineStarts[line])
        return TemplateLocation(templateName: templateName, line: line + 1, column: column, offset: offset)
    }

    /// The index of the last line starting at or before `offset`.
    private func lineIndex(containing offset: Int) -> Int {
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if lineStarts[middle] <= offset {
                low = middle
            } else {
                high = middle - 1
            }
        }
        return low
    }

    /// The column of `offset`, counted from the last location resolved when it is on the same line, forwards or
    /// backwards, and from the start of the line otherwise or when that is nearer. The work is proportional to the
    /// distance from the nearer of the two, so a parse that resolves each location near the one before, as a block
    /// resolves its opening tag at its end tag, stays linear however long the line.
    private mutating func column(at offset: Int, lineStart: Int) -> Int {
        let column: Int
        if last.lineStart != lineStart || offset - lineStart <= abs(offset - last.offset) {
            column = 1 + characters(in: lineStart..<offset)
        } else if last.offset <= offset {
            column = last.column + characters(in: last.offset..<offset)
        } else {
            column = last.column - characters(in: offset..<last.offset)
        }
        last = (offset, column, lineStart)
        return column
    }

    /// The number of characters that start in `range`, counted as Unicode scalars start.
    private func characters(in range: Range<Int>) -> Int {
        source[range].lazy.filter { !ASCII.isContinuation($0) }.count
    }
}
