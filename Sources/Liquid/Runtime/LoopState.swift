/// A loop being rendered, read through its `forloop` or `tablerowloop` object.
///
/// The object's fields are computed when a template reads them, so a loop builds no object per iteration.
struct LoopState {
    /// What kind of loop this is.
    enum Kind {
        /// A `for` loop, or `render … for`, and the name `forloop.name` reports.
        case forLoop(name: String)
        /// A `tablerow` loop and its number of columns.
        case tablerow(columns: Int)
    }

    let kind: Kind
    /// The number of iterations.
    let length: Int
    /// The enclosing `for` loop's position on ``RenderState/loops``, read as `forloop.parentloop`.
    let parent: Int?
    /// The current iteration, counted from 0.
    var index0 = 0

    /// The field `key` of the loop's object, or `nil` when it has none. `parentloop` is answered by
    /// ``Renderer/lookup(_:inLoop:)``.
    func field(_ key: String) -> LiquidValue? {
        if let common = commonField(key) {
            return common
        }
        switch kind {
        case .forLoop(let name): return key.asKeyword == "name" ? .string(name) : nil
        case .tablerow(let columns): return tablerowField(key, columns: columns)
        }
    }

    /// Every field of the loop's object but `parentloop`, in Shopify's order.
    var fieldNames: [String] {
        switch kind {
        case .forLoop: ["name", "length", "index", "index0", "rindex", "rindex0", "first", "last"]
        case .tablerow:
            [
                "length", "index", "index0", "rindex", "rindex0", "first", "last", "col", "col0", "col_first",
                "col_last", "row",
            ]
        }
    }

    private func commonField(_ key: String) -> LiquidValue? {
        switch key.asKeyword {
        case "length": .int(length)
        case "index": .int(index0 + 1)
        case "index0": .int(index0)
        case "rindex": .int(length - index0)
        case "rindex0": .int(length - index0 - 1)
        case "first": .bool(index0 == 0)
        case "last": .bool(index0 == length - 1)
        default: nil
        }
    }

    private func tablerowField(_ key: String, columns: Int) -> LiquidValue? {
        switch key.asKeyword {
        case "col": return .int(position.column0 + 1)
        case "col0": return .int(position.column0)
        case "col_first": return .bool(position.column0 == 0)
        case "col_last": return .bool(position.column0 + 1 == columns)
        case "row": return .int(position.row)
        default: return nil
        }
    }

    /// Whether this is a `tablerow` loop.
    var isTablerow: Bool {
        guard case .tablerow = kind else {
            return false
        }
        return true
    }

    /// The current `tablerow` cell's column, from 1.
    var column: Int {
        position.column0 + 1
    }

    /// The row after the current one, from 1.
    var nextRow: Int {
        position.row + 1
    }

    /// Whether the current `tablerow` cell ends its row and a new row starts after it: it is in the last column, it
    /// is not the last cell, and no `break` ends the table.
    func endsRow(after signal: RenderSignal) -> Bool {
        guard case .tablerow(let columns) = kind, position.column0 + 1 == columns, index0 != length - 1 else {
            return false
        }
        guard case .break = signal else {
            return true
        }
        return false
    }

    /// The current cell's column, from 0, and row, from 1. Columns wrap after `columns` cells; with no positive
    /// number of columns, every cell is on the first row.
    private var position: (column0: Int, row: Int) {
        guard case .tablerow(let columns) = kind, columns > 0 else {
            return (index0, 1)
        }
        return (index0 % columns, index0 / columns + 1)
    }
}
