/// Ruby's `item[property]` on an element, as `where`, `map`, `sort`, `uniq`, `compact` and `sum` read it.
///
/// This is not a path lookup: `{"a" => 1}["size"]` is `nil`, where `hash.size` in a template counts its keys. The
/// text a lookup searches or walks is charged to the call's ``WorkBudget``.
enum PropertyLookup {
    /// `item[property]`, or `nil` when the item cannot be indexed at all (Ruby's `NoMethodError`: floats, booleans,
    /// `nil`, ranges).
    ///
    /// A `nil` property, such as an undefined variable, reads nothing from a string, an integer or an array: Shopify
    /// renders `["x"] | reject: nosuchthing` as nothing, as if the item could not be indexed, though Ruby's `"x"[nil]`
    /// is a `TypeError`.
    ///
    /// - Throws: Shopify's "cannot select the property" error when the item can be indexed but not by `property`, as
    ///   an integer indexed by a string (Ruby's `TypeError`), and the limit error when the budget is spent.
    static func value(of item: LiquidValue, at property: LiquidValue, _ run: FilterRun) throws -> LiquidValue? {
        if property == .null, isIndexedByPosition(item) {
            return nil
        }
        switch item {
        case .object(let object):
            guard let key = property.stringValue else {
                return .null
            }
            try run.budget.step(reading: key.utf8.count)
            return object[key] ?? .null
        case .drop(let drop):
            let key = try dropKey(property, run)
            try run.budget.step(reading: key.utf8.count)
            try run.readDrop()
            if let scopes = run.context.selfScopes, let selfDrop = drop.base as? SelfDrop {
                return try scopes.value(of: key, in: selfDrop, run.budget) ?? .null
            }
            return drop.base.value(for: key) ?? .null
        case .string(let text), .safe(let text): return try substring(of: text, at: property, run)
        case .int(let number): return .int(try bit(of: number, at: property))
        case .array(let elements): return try element(of: elements, at: property)
        case .null, .bool, .double, .range: return nil
        }
    }

    /// Whether `item[property]` exists for some property: Ruby's `respond_to?(:[])`.
    static func isIndexable(_ item: LiquidValue) -> Bool {
        switch item {
        case .null, .bool, .double, .range: false
        default: true
        }
    }

    private static func isIndexedByPosition(_ item: LiquidValue) -> Bool {
        switch item {
        case .string, .safe, .int, .array: true
        default: false
        }
    }

    /// The name a drop is asked for: a string as it is, anything else as text built within the call's limit, so a
    /// property that holds a cyclic drop cannot make the lookup endless.
    private static func dropKey(_ property: LiquidValue, _ run: FilterRun) throws -> String {
        try property.stringValue ?? run.text(property)
    }

    /// Ruby's integer index: an `Int`, or a float truncated towards zero.
    private static func index(_ property: LiquidValue) throws -> Int {
        switch property {
        case .int(let index): return index
        case .double(let number) where number.isFinite:
            return Int(exactly: number.rounded(.towardZero)) ?? (number < 0 ? Int.min : Int.max)
        default: throw FilterError.property(property)
        }
    }

    private static func substring(of text: String, at property: LiquidValue, _ run: FilterRun) throws -> LiquidValue {
        if let needle = property.stringValue {
            try run.budget.charge(text.utf8.count)
            return ByteSearch.contains(text, needle) ? .string(needle) : .null
        }
        return try character(of: text, at: index(property), run)
    }

    /// The character at `position`, counting back from the end when it is negative, found by walking the text, with
    /// each step charged.
    private static func character(of text: String, at position: Int, _ run: FilterRun) throws -> LiquidValue {
        try run.budget.charge(Int(clamping: min(position.magnitude, UInt(text.utf8.count))))
        let scalars = text.unicodeScalars
        let start = position < 0 ? scalars.endIndex : scalars.startIndex
        let bound = position < 0 ? scalars.startIndex : scalars.endIndex
        guard let index = scalars.index(start, offsetBy: position, limitedBy: bound), index != scalars.endIndex else {
            return .null
        }
        return .string(String(scalars[index]))
    }

    private static func bit(of number: Int, at property: LiquidValue) throws -> Int {
        let position = try index(property)
        guard position >= 0 else {
            return 0
        }
        guard position < Int.bitWidth else {
            return number < 0 ? 1 : 0
        }
        return (number >> position) & 1
    }

    private static func element(of elements: [LiquidValue], at property: LiquidValue) throws -> LiquidValue {
        let position = try index(property)
        let resolved = position < 0 ? elements.count + position : position
        guard resolved >= 0, resolved < elements.count else {
            return .null
        }
        return elements[resolved]
    }
}
