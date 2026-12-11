/// The scopes `self` objects read, as they stand when a standard filter is called, so that a filter reading a
/// property of one, as `map` and `where` do, reads the variable of that name as the template would there.
///
/// The renderer builds one only for a render that has made a `self` object. It holds the scopes, the globals and
/// the loops by reference, so building it copies none of them.
final class SelfScopes: Sendable {
    /// The scopes, outermost first, each with its `self` object.
    let scopes: [SelfScope]
    /// The render's globals.
    let globals: [String: LiquidValue]
    /// The globals by their bytes when some global's name is not ASCII, as the renderer looks them up then.
    let globalsByBytes: [ByteKey: LiquidValue]?
    /// The loops being rendered, which a loop object in a scope refers to.
    let loops: [LoopState]

    init(
        scopes: [SelfScope], globals: [String: LiquidValue], globalsByBytes: [ByteKey: LiquidValue]?,
        loops: [LoopState]
    ) {
        self.scopes = scopes
        self.globals = globals
        self.globalsByBytes = globalsByBytes
        self.loops = loops
    }

    /// The variable `key` in the scope of `drop`, or `nil` when there is none, scored to `budget` as the renderer
    /// scores a variable read: the name hashed once per scope and table searched, a point per scope past the first
    /// two, and a point per field of a loop object built whole.
    func value(of key: String, in drop: SelfDrop, _ budget: WorkBudget) throws -> LiquidValue? {
        guard let scope = scopes.last(where: { $0.drop === drop }) else {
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
