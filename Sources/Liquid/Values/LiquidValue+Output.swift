extension LiquidValue {
    /// The text the value is written as, following Ruby's `to_s` as Shopify Liquid uses it: `nil` is empty, numbers
    /// use Ruby's notation (`1.0`, `1.0e+20`, `Infinity`), a range is `first..last`, and an object is shown as Ruby
    /// shows a hash. An array is its elements' text, flattened and joined without a separator, as `{{ }}` writes it.
    ///
    /// A value too deep or too large to write, such as a drop that contains itself, gives the text written before
    /// the walk stopped; a render writes such a value with ``forEachOutputPiece(visit:_:)`` and fails instead.
    package var outputText: String {
        if let piece = outputPiece {
            return piece.text
        }
        var text = ""
        var budget = Self.defaultTraversalBudget
        try? forEachOutputPiece(visit: { try Self.spend(&budget) }) { piece, _ in text += piece }
        return text
    }

    /// Calls `body` with each piece of text the value is written as, in order, and whether that piece is a
    /// ``safe(_:)`` value that is never escaped, visiting at most ``defaultTraversalBudget`` elements.
    ///
    /// - Throws: ``ValueTraversalFailure`` when the value nests too deeply or holds too many elements, and whatever
    ///   `body` throws.
    package func forEachOutputPiece(_ body: (String, Bool) throws -> Void) throws {
        var budget = Self.defaultTraversalBudget
        try forEachOutputPiece(visit: { try Self.spend(&budget) }, body)
    }

    /// Calls `body` with each piece of text the value is written as, and `visit` before each element, including
    /// those that write nothing, so a caller can charge the walk as it goes.
    ///
    /// Arrays are flattened with an explicit stack, so a deeply nested array never deepens the call stack, and each
    /// element is handed over on its own, so a caller that counts bytes can stop before the whole text is built.
    ///
    /// - Throws: ``ValueTraversalFailure/tooDeep`` past ``maxTraversalDepth``, as Ruby fails to flatten an array that
    ///   contains itself, and whatever `visit` and `body` throw.
    package func forEachOutputPiece(visit: () throws -> Void, _ body: (String, Bool) throws -> Void) throws {
        var pending: [IndexingIterator<[LiquidValue]>] = [[self].makeIterator()]
        while let last = pending.indices.last {
            guard let next = pending[last].next() else {
                pending.removeLast()
                continue
            }
            try visit()
            let element = next.resolvedForOutput
            guard case .array(let nested) = element else {
                try element.writeScalar(visit: visit, body)
                continue
            }
            guard pending.count < Self.maxTraversalDepth else {
                throw ValueTraversalFailure.tooDeep
            }
            pending.append(nested.makeIterator())
        }
    }

    /// Takes one element from `budget`, failing when it is spent.
    package static func spend(_ budget: inout Int) throws {
        guard budget > 0 else {
            throw ValueTraversalFailure.tooLarge
        }
        budget -= 1
    }

    /// The text of a value written in one piece, and whether it is a ``safe(_:)`` value that is never escaped;
    /// `nil` for an array or an object, and a drop that stands for one, which are written piece by piece.
    package var outputPiece: (text: String, isSafe: Bool)? {
        switch self {
        case .string(let text): (text, false)
        case .safe(let text): (text, true)
        case .null: ("", false)
        case .array, .object: nil
        case .drop: resolvedDropPiece
        default: (scalarText, false)
        }
    }

    /// A drop's piece: the piece of the value it stands for, or nothing for a drop that stands for itself, but for
    /// `self`, which Ruby writes as its class name.
    private var resolvedDropPiece: (text: String, isSafe: Bool)? {
        switch resolvedForOutput {
        case .drop(let drop): (drop.base is SelfDrop ? SelfDrop.text : "", false)
        case let plain: plain.outputPiece
        }
    }

    /// The value a drop stands for when it is written or compared, or the value itself. A drop is resolved once: one
    /// that stands for another drop stands for `nil`, so resolving never follows a chain of drops.
    package var resolvedForOutput: LiquidValue {
        guard case .drop(let drop) = self, let plain = drop.base.toLiquid() else {
            return self
        }
        if case .drop = plain {
            return .null
        }
        return plain
    }

    private func writeScalar(visit: () throws -> Void, _ body: (String, Bool) throws -> Void) throws {
        switch self {
        case .drop(let drop) where drop.base is SelfDrop: try body(SelfDrop.text, false)
        case .null, .drop: return
        case .safe(let text): try body(text, true)
        case .string(let text): try body(text, false)
        case .object: try RubyInspection.write(self, visit: visit) { try body($0, false) }
        case .double:
            try RubyInspection.visitFloat(visit)
            try body(scalarText, false)
        default: try body(scalarText, false)
        }
    }

    /// The text of a scalar: a boolean, a number or a range.
    private var scalarText: String {
        switch self {
        case .bool(let value): value ? "true" : "false"
        case .int(let value): String(value)
        case .double(let value): Self.rubyText(value)
        case .range(let range): "\(range.lowerBound)..\(range.upperBound)"
        default: ""
        }
    }

    /// A double as Ruby's `Float#to_s` writes it: `1.0`, `0.0001`, `1.0e-05`, `9999999999999998.0`, `1.0e+16`,
    /// `NaN`, `Infinity`.
    package static func rubyText(_ value: Double) -> String {
        RubyFloat.text(value)
    }
}
