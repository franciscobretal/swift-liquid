/// The scopes `self` objects read, as they stand when a standard filter that reads properties is called, so that a
/// property of a `self` object, read by `map` or `where`, is the variable of that name as the template would read it
/// there.
///
/// The renderer binds one to ``current`` only around a call of a filter that reads properties, in a render that has
/// made a `self` object; any other filter call, and every call in a render without one, binds nothing. It holds the
/// scopes, the globals and the loops by reference, so making one copies none of them.
struct SelfScopes: Sendable {
    /// The scopes that hold a `self` object, bound around a standard filter call that may read through one.
    @TaskLocal static var current: SelfScopes?

    /// The scopes set aside by `render`, outermost first, as the renderer keeps them.
    let outer: [SelfScope]
    /// The current scope, when it has a `self` object.
    let innermost: SelfScope?
    /// The render's globals.
    let globals: [String: LiquidValue]
    /// The globals by their bytes when some global's name is not ASCII, as the renderer looks them up then.
    let globalsByBytes: [ByteKey: LiquidValue]?
    /// The loops being rendered, which a loop object in a scope refers to.
    let loops: [LoopState]

    /// The variable `key` in the scope of `drop`, or `nil` when there is none, scored to `budget` as the renderer
    /// scores a key read through `self`: a point per scope set aside that is searched to find the drop's, the name
    /// hashed once per scope and table searched, a point per scope past the first two, and a point per field of a
    /// loop object built whole.
    ///
    /// The variable `self`, when nothing holds it, is the drop itself, as Shopify's `SelfDrop#[]` reads it.
    func value(of key: String, in drop: SelfDrop, _ budget: WorkBudget) throws -> LiquidValue? {
        guard let scope = try scope(of: drop, budget) else {
            return nil
        }
        let name = Name(key)
        let tables = scope.frames.count + Renderer.tablesPastScopes
        let (hashed, overflow) = key.utf8.count.multipliedReportingOverflow(by: tables)
        try budget.step(reading: overflow ? Int.max : hashed)
        let (found, searched) = scope.find(name)
        try budget.step(reading: max(0, searched - Renderer.freeScopes) * LiquidValue.textBytesPerPoint)
        switch found {
        case .value(let value):
            return value
        case .loop(let index):
            try budget.step(reading: Renderer.loopObjectCost(index, in: loops) * LiquidValue.textBytesPerPoint)
            return Renderer.loopObject(index, in: loops)
        case nil:
            return global(name, orSelfOf: scope.drop)
        }
    }

    /// The scope `drop` reads: the current one, or one set aside, found by a search scored a point per scope it
    /// passes, the whole list when the drop's scope has ended or belongs to another render.
    private func scope(of drop: SelfDrop, _ budget: WorkBudget) throws -> SelfScope? {
        if let innermost, innermost.drop === drop {
            return innermost
        }
        let position = outer.lastIndex { $0.drop === drop }
        try budget.step(reading: (outer.count - (position ?? 0)) * LiquidValue.textBytesPerPoint)
        return position.map { outer[$0] }
    }

    /// The global `name`, matched by its bytes as the renderer matches it, or for `self`, when no global holds a
    /// value of that name, the scope's `self` object.
    private func global(_ name: Name, orSelfOf drop: SelfDrop) -> LiquidValue? {
        let value = globalsByBytes.map { $0[ByteKey(text: name.text)] } ?? (name.isASCII ? globals[name.text] : nil)
        guard name.isSelf, value == nil || value == .null else {
            return value
        }
        return .drop(AnyLiquidDrop(drop))
    }
}
