extension LiquidValue {
    /// The text a scalar value is written as, following Ruby's `to_s` as Shopify Liquid uses it: `nil` is empty,
    /// numbers use Ruby's notation (`1.0`, `1.0e+20`, `Infinity`), a range is `first..last`, and an object is shown
    /// as Ruby shows a hash. An array is its elements' text, flattened and joined without a separator, as `{{ }}`
    /// writes it.
    package var outputText: String {
        if let piece = outputPiece {
            return piece.text
        }
        var text = ""
        forEachOutputPiece { piece, _ in text += piece }
        return text
    }

    /// Calls `body` with each piece of text the value is written as, in order, and whether that piece is a
    /// ``safe(_:)`` value that is never escaped.
    ///
    /// Arrays are flattened with an explicit stack, so a deeply nested array never deepens the call stack, and each
    /// element is handed over on its own, so a caller that counts bytes can stop before the whole text is built.
    package func forEachOutputPiece(_ body: (String, Bool) throws -> Void) rethrows {
        var pending: [IndexingIterator<[LiquidValue]>] = [[self].makeIterator()]
        while !pending.isEmpty {
            guard let next = pending[pending.count - 1].next() else {
                pending.removeLast()
                continue
            }
            let element = next.resolvedForOutput
            if case .array(let nested) = element {
                pending.append(nested.makeIterator())
                continue
            }
            try element.writeScalar(body)
        }
    }

    /// The text a value that is not an array is written as, and whether it is a ``safe(_:)`` value that is never
    /// escaped; `nil` for an array, or a drop that stands for one, whose elements are written one by one.
    package var outputPiece: (text: String, isSafe: Bool)? {
        switch self {
        case .string(let text): (text, false)
        case .safe(let text): (text, true)
        case .null: ("", false)
        case .array: nil
        case .drop: resolvedDropPiece
        default: (scalarText, false)
        }
    }

    /// A drop's piece: the piece of the value it stands for, or nothing for a drop that stands for itself.
    private var resolvedDropPiece: (text: String, isSafe: Bool)? {
        switch resolvedForOutput {
        case .drop: ("", false)
        case let plain: plain.outputPiece
        }
    }

    /// The value a drop stands for when it is written or compared, or the value itself.
    package var resolvedForOutput: LiquidValue {
        guard case .drop(let drop) = self, let plain = drop.base.toLiquid() else {
            return self
        }
        if case .drop = plain {
            return .null
        }
        return plain
    }

    private func writeScalar(_ body: (String, Bool) throws -> Void) rethrows {
        switch self {
        case .null, .drop: return
        case .safe(let text): try body(text, true)
        case .string(let text): try body(text, false)
        default: try body(scalarText, false)
        }
    }

    /// The text of a value that is not a string or an array.
    private var scalarText: String {
        switch self {
        case .bool(let value): value ? "true" : "false"
        case .int(let value): String(value)
        case .double(let value): Self.rubyText(value)
        case .range(let range): "\(range.lowerBound)..\(range.upperBound)"
        case .object: RubyInspection.inspect(self)
        default: ""
        }
    }

    /// A double as Ruby's `Float#to_s` writes it. Swift and Ruby both print the shortest text that reads back as the
    /// same double and switch to exponents at the same magnitudes; Ruby always keeps a fraction digit and spells the
    /// infinities and NaN out.
    package static func rubyText(_ value: Double) -> String {
        guard value.isFinite else {
            return value.isNaN ? "NaN" : (value < 0 ? "-Infinity" : "Infinity")
        }
        let text = value.description
        guard let exponent = text.firstIndex(of: "e") else {
            return text
        }
        let mantissa = text[..<exponent]
        return mantissa.contains(".") ? text : mantissa + ".0" + text[exponent...]
    }
}
