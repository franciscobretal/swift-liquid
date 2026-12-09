/// What a variable path has reached so far: a value, or a loop object read field by field.
private enum Reached {
    case value(LiquidValue)
    case loop(Int)
}

extension Renderer {
    /// The value at the end of `path`, or `nil` (or an error in ``UndefinedMode/strict``) when a step finds nothing.
    func evaluate(_ path: VariablePath) throws -> LiquidValue {
        var reached = try root(path)
        var index = 0
        while index < path.lookups.count, let current = reached {
            reached = step(current, try evaluate(path.lookups[index]))
            index += 1
        }
        guard let reached else {
            return try undefined(path)
        }
        return value(of: reached)
    }

    @inline(never)
    private func root(_ path: VariablePath) throws -> Reached? {
        try rootName(path.root).flatMap(find)
    }

    /// The value of the variable `name` as `include` reads it when given no value: `nil` when it does not exist.
    func variable(named name: String) -> LiquidValue {
        find(name).map(value) ?? .null
    }

    private func rootName(_ root: PathSegment) throws -> String? {
        switch root {
        case .key(let name): return name
        case .index: return nil
        case .expression(let expression): return try evaluate(expression).stringValue
        }
    }

    private func evaluate(_ segment: PathSegment) throws -> LiquidValue {
        guard case .expression(let expression) = segment else {
            return Self.constantKey(segment)
        }
        return try evaluate(expression)
    }

    private static func constantKey(_ segment: PathSegment) -> LiquidValue {
        switch segment {
        case .key(let key): .string(key)
        case .index(let index): .int(index)
        case .expression: .null
        }
    }

    /// Scopes from the innermost out, then the `increment` counters, then the globals.
    private func find(_ name: String) -> Reached? {
        for frame in state.frames.reversed() {
            if let loop = frame.loop, loop.name == name {
                return .loop(loop.index)
            }
            if let value = frame.variables[name] {
                return .value(value)
            }
        }
        if let counter = state.counters[name] {
            return .value(.int(counter))
        }
        return globals[name].map(Reached.value)
    }

    @inline(never)
    private func step(_ reached: Reached, _ key: LiquidValue) -> Reached? {
        switch reached {
        case .value(let value): return value.lookup(key).map(Reached.value)
        case .loop(let index): return lookup(key, inLoop: index)
        }
    }

    /// A field of a loop object, or its `parentloop`.
    private func lookup(_ key: LiquidValue, inLoop index: Int) -> Reached? {
        let loop = state.loops[index]
        guard key.stringValue == "parentloop", case .forLoop = loop.kind else {
            return key.stringValue.flatMap(loop.field).map(Reached.value)
        }
        return loop.parent.map(Reached.loop) ?? .value(.null)
    }

    @inline(never)
    private func value(of reached: Reached) -> LiquidValue {
        switch reached {
        case .value(let value): value
        case .loop(let index): loopObject(index)
        }
    }

    /// A loop object as a whole, for a template that outputs it or passes it on. Its recursion follows
    /// `parentloop`, which is bounded by the nesting of loops.
    private func loopObject(_ index: Int) -> LiquidValue {
        let loop = state.loops[index]
        var object = LiquidObject(loop.fieldNames.compactMap { name in loop.field(name).map { (name, $0) } })
        if case .forLoop = loop.kind {
            object["parentloop"] = loop.parent.map(loopObject) ?? .null
        }
        return .object(object)
    }

    @inline(never)
    private func undefined(_ path: VariablePath) throws -> LiquidValue {
        guard environment.undefined == .strict else {
            return .null
        }
        throw failure(.undefinedVariable, "undefined variable \(Self.describe(path))")
    }

    /// `path` as a template writes it, for error messages.
    private static func describe(_ path: VariablePath) -> String {
        ([path.root] + path.lookups).enumerated().map { position, segment in
            switch segment {
            case .key(let key): position == 0 ? key : ".\(key)"
            case .index(let index): "[\(index)]"
            case .expression: "[…]"
            }
        }.joined()
    }
}
