extension Renderer {
    /// The value at the end of `path`, or `nil` (or an error in ``UndefinedMode/strict``) when a step finds nothing.
    ///
    /// Each step after the root scores a point, as a node does, and a key scores its text as a name does: a key is
    /// hashed whole, or compared, to find it.
    mutating func evaluate(_ path: VariablePath) throws -> LiquidValue {
        try charge(path.lookups.count)
        var reached = try root(path)
        var index = 0
        while index < path.lookups.count, let current = reached {
            reached = try step(current, path.lookups[index])
            index += 1
        }
        guard let reached else {
            return try undefined(path)
        }
        return try value(of: reached)
    }

    @inline(never)
    private mutating func root(_ path: VariablePath) throws -> Reached? {
        switch path.root {
        case .key(let name), .command(let name): return try find(name)
        case .index: return nil
        case .expression(let expression): return try evaluate(expression).stringValue.flatMap { try find(Name($0)) }
        }
    }

    /// The value of the variable `name` as `include` reads it when given no value: `nil` when it does not exist.
    mutating func variable(named name: String) throws -> LiquidValue {
        try find(Name(name)).map { try value(of: $0) } ?? .null
    }

    /// The variable `name` as the scopes and the `increment` counters hold it, never a global: `nil` when neither
    /// holds it. Scored as ``find(_:fallingBackToSelf:)`` scores a read.
    mutating func scopedVariable(named name: String) throws -> LiquidValue? {
        let name = Name(name)
        try chargeName(name, times: state.frames.count + 1)
        let (found, searched) = state.frames.variable(named: name)
        try chargeSearch(of: searched)
        if let found {
            return try value(of: found)
        }
        guard !state.counters.isEmpty, let counter = state.counters[ByteKey(text: name.text)] else {
            return nil
        }
        return .int(counter)
    }

    /// Scopes from the innermost out, then the `increment` counters, then the globals, then, for `self` and unless
    /// a key read from a `self` object asks, the scope's `self` object. In a scope, a variable comes before the loop
    /// object, so `{% for forloop in … %}` and a `render` argument named `forloop` win, as in Shopify, where they are
    /// set after it.
    ///
    /// Each scope searched is a hash lookup, so a read deep inside nested loops and partials costs in proportion to
    /// their depth, and scores so past ``freeScopes``.
    mutating func find(_ name: Name, fallingBackToSelf: Bool = true) throws -> Reached? {
        try chargeName(name, times: state.frames.count + Self.tablesPastScopes)
        let (found, searched) = state.frames.variable(named: name)
        try chargeSearch(of: searched)
        if let found {
            return found
        }
        if !state.counters.isEmpty, let counter = state.counters[ByteKey(text: name.text)] {
            return .value(.int(counter))
        }
        guard let value = global(name) else {
            return fallingBackToSelf ? selfObject(for: name) : nil
        }
        // A global `self` of nil leaves `self` the scope's object, as Shopify's lookup treats nil as not found.
        if case .null = value, name.isSelf {
            return selfObject(for: name)
        }
        return .value(value)
    }

    /// Scores the hashing of a name the template spells `times` over, as ``chargeName(_:times:)-(String,_)`` does.
    mutating func chargeName(_ name: Name, times: Int = 1) throws {
        try chargeHashing(costing: name.cost, times: times)
    }

    /// Scores the hashing of a name from the template `times` over, as text read: a name is hashed whole each time
    /// it is looked up or stored, and a template may name a variable, counter, loop variable or partial with up to
    /// ``LiquidLimits/maxSourceBytes`` of text. A name shorter than ``LiquidValue/textBytesPerPoint`` costs nothing.
    mutating func chargeName(_ name: String, times: Int = 1) throws {
        try chargeHashing(costing: LiquidValue.textCost(name.utf8.count), times: times)
    }

    private mutating func chargeHashing(costing cost: Int, times: Int) throws {
        guard cost > 0 else {
            return
        }
        try charge(cost.multipliedReportingOverflow(by: times).overflow ? Int.max : cost * times)
    }

    /// The tables a variable read may search past the scopes, each hashing its name: the counters and the globals.
    static let tablesPastScopes = 2

    /// How many scopes a variable lookup searches before the rest score: a read inside a loop, or a loop and an
    /// `include`, searches no further than a template's own scope for free.
    static let freeScopes = 2

    /// Scores a point for each scope searched past ``freeScopes``, each a hash lookup that takes about as long as a
    /// node.
    mutating func chargeSearch(of scopes: Int) throws {
        guard scopes > Self.freeScopes else {
            return
        }
        try charge(scopes - Self.freeScopes)
    }

    /// One step of a path. A key that is an expression may hold a path as deep as the parser allows, and this
    /// function's frame stays on the stack for each level, so each kind of step is taken in a function of its own.
    @inline(never)
    private mutating func step(_ reached: Reached, _ segment: PathSegment) throws -> Reached? {
        switch segment {
        case .key(let name): return try step(reached, named: name)
        case .command(let key): return try step(reached, key: .string(key.text), commands: true)
        case .index(let index): return try step(reached, key: .int(index), commands: false)
        case .expression(let expression): return try step(reached, computing: expression)
        }
    }

    /// A step by a key the template spells. The common one, a key read from an object, is taken without the key
    /// made a value first.
    private mutating func step(_ reached: Reached, named name: Name) throws -> Reached? {
        guard case .value(.object(let object)) = reached else {
            return try step(reached, key: .string(name.text), commands: false)
        }
        try chargeName(name)
        return object.value(for: name).map(Reached.value)
    }

    /// A step by a key that is an expression, evaluated here.
    @inline(never)
    private mutating func step(_ reached: Reached, computing expression: Expression) throws -> Reached? {
        try step(reached, key: evaluate(expression), commands: false)
    }

    private mutating func step(_ reached: Reached, key: LiquidValue, commands: Bool) throws -> Reached? {
        if let text = key.stringValue {
            try chargeName(text)
        }
        switch reached {
        case .loop(let index): return lookup(key, inLoop: index)
        case .value(let value): return try lookup(key, in: value, commands: commands)
        }
    }

    private mutating func lookup(_ key: LiquidValue, in value: LiquidValue, commands: Bool) throws -> Reached? {
        try chargeLookup(of: key, in: value, commands: commands)
        if case .drop(let drop) = value {
            // The host's code runs for the key, so the call counts as a node does.
            try countNode()
            if hasSelfObject, let selfDrop = drop.base as? SelfDrop {
                return try lookup(key, inSelf: selfDrop)
            }
        }
        if let found = value.lookup(key, commands: commands) {
            return .value(found)
        }
        // An array answers an integer index past its end with nil, which is not undefined, as in Shopify.
        guard case .array = value, case .int = key else {
            return nil
        }
        return .value(.null)
    }

    /// Counting a string's characters for `size` reads all of it, so it is charged for its bytes.
    private mutating func chargeLookup(of key: LiquidValue, in value: LiquidValue, commands: Bool) throws {
        guard commands, let text = value.stringValue, key.stringValue?.asKeyword == "size" else {
            return
        }
        try charge(LiquidValue.textCost(text.utf8.count))
    }

    /// A field of a loop object, or its `parentloop`.
    private mutating func lookup(_ key: LiquidValue, inLoop index: Int) -> Reached? {
        let loop = state.loops[index]
        guard key.stringValue?.asKeyword == "parentloop", case .forLoop = loop.kind else {
            return key.stringValue.flatMap { loop.field($0.asKeyword) }.map(Reached.value)
        }
        return loop.parent.map(Reached.loop) ?? .value(.null)
    }

    @inline(never)
    private mutating func value(of reached: Reached) throws -> LiquidValue {
        switch reached {
        case .value(let value): return value
        case .loop(let index):
            try charge(Self.loopObjectCost(index, in: state.loops))
            return Self.loopObject(index, in: state.loops)
        }
    }

    /// The score of building a loop object whole: a point for each field of it and of each `parentloop` it holds, so
    /// that reading `forloop` deep inside nested loops costs what building the chain does.
    static func loopObjectCost(_ index: Int, in loops: [LoopState]) -> Int {
        var fields = 0
        var current: Int? = index
        while let position = current {
            let loop = loops[position]
            fields += loop.fieldNames.count + 1
            current = loop.isTablerow ? nil : loop.parent
        }
        return fields
    }

    /// A loop object as a whole, for a template that outputs it or passes it on. Its recursion follows
    /// `parentloop`, which is bounded by the nesting of loops.
    static func loopObject(_ index: Int, in loops: [LoopState]) -> LiquidValue {
        let loop = loops[index]
        var fields = LiquidObject(loop.fieldNames.compactMap { name in loop.field(name).map { (name, $0) } })
        if case .forLoop = loop.kind {
            fields["parentloop"] = loop.parent.map { loopObject($0, in: loops) } ?? .null
        }
        let className = loop.isTablerow ? "Liquid::TablerowloopDrop" : "Liquid::ForloopDrop"
        return .drop(AnyLiquidDrop(LoopDrop(fields: fields, className: className)))
    }

    @inline(never)
    private mutating func undefined(_ path: VariablePath) throws -> LiquidValue {
        guard environment.undefined == .strict else {
            return .null
        }
        throw failure(.undefinedVariable, "undefined variable \(Self.describe(path))")
    }

    /// `path` as a template writes it, for error messages.
    private static func describe(_ path: VariablePath) -> String {
        ([path.root] + path.lookups).enumerated().map { position, segment in
            switch segment {
            case .key(let key), .command(let key): position == 0 ? key.text : ".\(key.text)"
            case .index(let index): "[\(index)]"
            case .expression: "[…]"
            }
        }.joined()
    }
}
