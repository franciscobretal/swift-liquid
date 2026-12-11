extension Renderer {
    /// The scope's `self` object for `name` when it is `self`, which no variable, counter or global holds, as in
    /// Shopify; `nil` for any other name.
    mutating func selfObject(for name: Name) -> Reached? {
        guard name.isSelf else {
            return nil
        }
        return .value(.drop(AnyLiquidDrop(currentSelf())))
    }

    /// The current scope's `self` object: made the first time the scope reads `self`, then the same one for as long
    /// as the scope lasts, so that two reads of it are equal.
    private mutating func currentSelf() -> SelfDrop {
        if let drop = state.selfDrop {
            return drop
        }
        let drop = SelfDrop()
        state.selfDrop = drop
        return drop
    }

    /// A key read from a `self` object: the variable of that name in the object's scope, read as the template would
    /// read it there, and scored so. Only a string names a variable. The object of a scope that has ended, or that
    /// belongs to another render, reads nothing.
    mutating func lookup(_ key: LiquidValue, inSelf drop: SelfDrop) throws -> Reached? {
        guard let text = key.stringValue else {
            return nil
        }
        let name = Name(text)
        guard drop !== state.selfDrop else {
            return try find(name)
        }
        guard let position = state.outerScopes.lastIndex(where: { $0.drop === drop }) else {
            return nil
        }
        // Finding the scope is a search through the partials set aside, a point for each.
        try charge(state.outerScopes.count - position)
        return try find(name, in: state.outerScopes[position])
    }

    /// What `name` reads in a scope set aside while a partial renders, scored as a read in the current scope is.
    private mutating func find(_ name: Name, in scope: SelfScope) throws -> Reached? {
        try chargeName(name, times: scope.frames.count + Self.tablesPastScopes)
        let (found, searched) = scope.find(name)
        try chargeSearch(of: searched)
        if let found {
            return found
        }
        guard let value = global(name), value != .null || !name.isSelf else {
            return name.isSelf ? .value(.drop(AnyLiquidDrop(scope.drop))) : nil
        }
        return .value(value)
    }

    /// Sets the current scope's `self` object aside as `render` isolates a partial, keeping its scope where a key read
    /// from it finds it, and starts the partial without one. Nothing is kept for a scope that never read `self`,
    /// since nothing can read it then.
    mutating func setSelfAside() -> SelfDrop? {
        guard let drop = state.selfDrop else {
            return nil
        }
        state.outerScopes.append(SelfScope(drop: drop, frames: state.frames, counters: state.counters))
        state.selfDrop = nil
        return drop
    }

    /// Restores the `self` object ``setSelfAside()`` set aside, as the partial ends.
    mutating func restoreSelf(_ drop: SelfDrop?) {
        if drop != nil {
            state.outerScopes.removeLast()
        }
        state.selfDrop = drop
    }

    /// The scopes that `self` objects read, as they stand, for a standard filter that reads a property of one;
    /// `nil` when the render has made none, which is when no filter can be handed one. Every standard filter call
    /// asks, so the answer for a render without `self` is one inlined check.
    @inline(__always)
    mutating func selfScopesForFilters() -> SelfScopes? {
        guard state.selfDrop != nil || !state.outerScopes.isEmpty else {
            return nil
        }
        return currentSelfScopes()
    }

    @inline(never)
    private mutating func currentSelfScopes() -> SelfScopes {
        var scopes = state.outerScopes
        if let drop = state.selfDrop {
            scopes.append(SelfScope(drop: drop, frames: state.frames, counters: state.counters))
        }
        let globalsByBytes = globalNamesAreASCII ? nil : globalsByBytes
        return SelfScopes(scopes: scopes, globals: globals, globalsByBytes: globalsByBytes, loops: state.loops)
    }
}
