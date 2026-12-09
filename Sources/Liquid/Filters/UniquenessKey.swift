/// What `uniq` tells elements apart by, as Ruby's `eql?` does: a string by its UTF-8 bytes, so that a safe and a plain
/// string with the same text are one and a precomposed `é` differs from `e` with a combining accent; any other value
/// by its inspected text, so that `1` and `1.0` are two and every NaN, at any depth, is one NaN; and a drop that
/// stands for itself by its identity.
///
/// Comparing by text keeps the set linear: NaN never equals itself, so keys holding NaNs would otherwise each start
/// a new chain of equal hashes.
enum UniquenessKey: Hashable {
    case string(ByteKey)
    case text(String)
    case drop(LiquidValue)

    /// The key of `element`, or of its property when the call has one, or `nil` when the property cannot be read.
    /// Reading the key is charged to the call's budget.
    init?(of element: LiquidValue, _ run: FilterRun) throws {
        guard let key = try run.argument(0).map({ try PropertyLookup.value(of: element, at: $0, run) }) ?? element
        else {
            return nil
        }
        try run.budget.charge(reading: key)
        switch key.resolvedForOutput {
        case .string(let text), .safe(let text):
            self = .string(ByteKey(text: text))
        case .drop:
            self = .drop(key)
        case let other:
            var builder = run.textBuilder()
            try FilterValues.traversing { try RubyInspection.write(other) { try builder.append($0) } }
            self = .text(builder.string)
        }
    }
}
