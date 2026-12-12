/// The text that tells an entry of an analysis apart from every other: everything the entry holds, written so that
/// two entries write the same text only when they hold the same values, every string byte for byte.
///
/// Each part writes itself so that its end is known without what follows: a string as its length in bytes, a colon
/// and its bytes; a number as its digits and a semicolon; an enumeration as a letter for its case, then its payload;
/// a list as its count, then its elements. So the text of a whole entry is never the text of another. Writing it
/// costs a few instructions per byte, where `dump`, which this replaces, reflected on every field and took about
/// 280,000 instructions per entry.
///
/// The entry's own location is written with the number of its template's name, not the name, which may be as long
/// as a source and would otherwise be copied into the key of every entry located in that template.
struct UniqueKey {
    private(set) var text = ""
    /// The number of the name of the template the entry's own location is in.
    private let name: Int

    init(name: Int) {
        self.name = name
    }

    var byteKey: ByteKey {
        ByteKey(text: text)
    }

    mutating func write(_ string: String) {
        text += String(string.utf8.count)
        text += ":"
        text += string
    }

    mutating func write(_ number: Int) {
        text += String(number)
        text += ";"
    }

    mutating func write(_ flag: Bool) {
        text += flag ? "t" : "f"
    }

    mutating func write(_ string: String?) {
        guard let string else {
            return tag("n")
        }
        tag("s")
        write(string)
    }

    /// The case of an enumeration, a letter that no other case of the same enumeration writes.
    mutating func tag(_ letter: Unicode.Scalar) {
        text.unicodeScalars.append(letter)
    }

    /// The entry's own location, in the template whose name is numbered ``name``.
    mutating func write(_ location: TemplateLocation) {
        write(name)
        write(location.line)
        write(location.column)
        write(location.offset)
    }

    /// A location that may be in any template, such as an error's: written with its template's name.
    private mutating func write(anywhere location: TemplateLocation?) {
        guard let location else {
            return tag("n")
        }
        tag("s")
        write(location.templateName)
        write(location.line)
        write(location.column)
        write(location.offset)
    }

    mutating func write(_ lookup: VariableLookup) {
        write(lookup.components.count)
        for component in lookup.components {
            write(component)
        }
    }

    private mutating func write(_ component: PathComponent) {
        switch component {
        case .key(let key):
            tag("k")
            write(key)
        case .index(let index):
            tag("i")
            write(index)
        case .dynamic:
            tag("d")
        }
    }

    mutating func write(_ summary: ExpressionSummary) {
        write(summary.kind)
        write(summary.filters.count)
        for filter in summary.filters {
            write(filter)
        }
        write(summary.variables.count)
        for variable in summary.variables {
            write(variable)
        }
    }

    /// Its recursion follows a range's bounds, which ``LiquidLimits/maxParseDepth`` bounds when the template is
    /// parsed.
    private mutating func write(_ kind: ExpressionSummary.Kind) {
        switch kind {
        case .literal(let value):
            tag("l")
            write(literal: value)
        case .variable(let lookup):
            tag("v")
            write(lookup)
        case .range(let lower, let upper):
            tag("r")
            write(lower)
            write(upper)
        case .empty: tag("e")
        case .blank: tag("b")
        case .condition: tag("c")
        }
    }

    /// A literal a template writes: nil, a boolean, a number or a string. No template writes any other value; one is
    /// written by its case, and a range by its bounds, without reading what an array, object or drop holds.
    private mutating func write(literal value: LiquidValue) {
        switch value {
        case .null: tag("n")
        case .bool(let flag):
            tag("b")
            write(flag)
        case .int(let number):
            tag("i")
            write(number)
        case .double(let number):
            tag("d")
            text += String(number.bitPattern)
            text += ";"
        case .string(let string):
            tag("s")
            write(string)
        case .safe(let string):
            tag("h")
            write(string)
        case .range(let range):
            tag("r")
            write(range.lowerBound)
            write(range.upperBound)
        case .array: tag("a")
        case .object: tag("o")
        case .drop: tag("p")
        }
    }

    mutating func write(_ error: LiquidError?) {
        guard let error else {
            return tag("n")
        }
        tag("s")
        write(error.kind)
        write(error.message)
        write(anywhere: error.location)
    }

    private mutating func write(_ kind: LiquidError.Kind) {
        switch kind {
        case .syntax: tag("s")
        case .render: tag("r")
        case .limitExceeded(let limit):
            tag("l")
            write(limit)
        case .undefinedVariable: tag("v")
        case .undefinedFilter: tag("f")
        case .argument: tag("a")
        }
    }

    mutating func write(_ limit: LimitKind) {
        write(limit.rawValue)
    }
}
