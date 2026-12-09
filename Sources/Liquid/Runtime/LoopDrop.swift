/// A loop object passed on as a whole, as `{% assign loop = forloop %}` or `{{ forloop }}` do: its fields as they
/// were when it was read, and, written out, the name of Shopify's drop class, as Ruby writes a drop.
final class LoopDrop: LiquidDrop {
    private let fields: LiquidObject
    private let className: String

    init(fields: LiquidObject, className: String) {
        self.fields = fields
        self.className = className
    }

    func value(for key: String) -> LiquidValue? {
        fields[key]
    }

    func toLiquid() -> LiquidValue? {
        .string(className)
    }
}
