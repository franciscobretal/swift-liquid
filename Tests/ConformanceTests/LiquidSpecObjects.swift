import Liquid

/// liquid-spec's standard test objects (its `docs/test_drops.md`), built where a case's environment names them.
///
/// A case writes an object as `"instantiate:Name"`, `"instantiate:Name.new(argument)"`, or a one-key object
/// `{"instantiate:Name": parameters}`. The objects with a Swift version here are the portable ones; `ErrorDrop` has
/// none, because a ``LiquidDrop`` cannot throw, and liquid-spec's Ruby-only objects have none either. A name without
/// a Swift version is left as written, as liquid-spec leaves a name it does not know.
enum LiquidSpecObjects {
    private static let prefix = "instantiate:"

    /// liquid-spec's standard test objects, portable by design; all but `ErrorDrop` have a Swift version here.
    static let standardNames: Set<String> = [
        "BooleanDrop", "NumberDrop", "StringDrop", "MethodDrop", "IndexDrop", "SequenceDrop", "NilDrop", "OpaqueDrop",
        "ErrorDrop", "NestedDrop",
    ]

    /// The names of the test objects `value` names that are not standard: Ruby classes of liquid-spec's own tests.
    static func rubyOnlyNames(in value: LiquidValue) -> Set<String> {
        switch value {
        case .string(let text): rubyOnly(name(in: text))
        case .array(let elements): elements.reduce(into: []) { $0.formUnion(rubyOnlyNames(in: $1)) }
        case .object(let object):
            object.reduce(into: []) { names, member in
                names.formUnion(rubyOnly(name(in: member.key)))
                names.formUnion(rubyOnlyNames(in: member.value))
            }
        default: []
        }
    }

    private static func rubyOnly(_ name: String?) -> Set<String> {
        guard let name, !standardNames.contains(name) else {
            return []
        }
        return [name]
    }

    /// The class name in `instantiate:Name`, `instantiate:Name:` or `instantiate:Name.new(argument)`.
    private static func name(in text: String) -> String? {
        guard text.hasPrefix(prefix) else {
            return nil
        }
        let name = text.dropFirst(prefix.count).prefix { $0 != "." && $0 != ":" }
        return String(name)
    }

    /// `value` with every test object it names built.
    static func resolve(_ value: LiquidValue) -> LiquidValue {
        switch value {
        case .string(let text): instance(described: text) ?? value
        case .array(let elements): .array(elements.map(resolve))
        case .object(let object): instance(described: object) ?? .object(resolvedMembers(object))
        default: value
        }
    }

    private static func resolvedMembers(_ object: LiquidObject) -> LiquidObject {
        var resolved = LiquidObject()
        for (key, member) in object {
            resolved[key] = resolve(member)
        }
        return resolved
    }

    private static func instance(described text: String) -> LiquidValue? {
        guard text.hasPrefix(prefix) else {
            return nil
        }
        let name = text.dropFirst(prefix.count)
        guard let open = name.firstIndex(of: "."), name.hasSuffix(")") else {
            return instance(String(name), .object([:]))
        }
        let argument = name[name.index(open, offsetBy: ".new(".count)..<name.index(before: name.endIndex)]
        return instance(String(name[..<open]), Int(argument).map(LiquidValue.int) ?? .string(String(argument)))
    }

    private static func instance(described object: LiquidObject) -> LiquidValue? {
        guard object.count == 1, let (key, parameters) = object.first(where: { _ in true }), key.hasPrefix(prefix)
        else {
            return nil
        }
        let name = key.dropFirst(prefix.count)
        return instance(String(name.hasSuffix(":") ? name.dropLast() : name), resolve(parameters))
    }

    /// The object called `name`, built from `parameters`, or `nil` when it has no Swift version.
    static func instance(_ name: String, _ parameters: LiquidValue) -> LiquidValue? {
        let value = SuiteValues.dictionary(parameters)["value"]
        let integer: Int? = if case .int(let integer) = value { integer } else { nil }
        let drop: (any LiquidDrop)? =
            switch name {
            case "BooleanDrop": BooleanDrop(value: value == .bool(true))
            case "NumberDrop": NumberDrop(value: integer ?? 0)
            case "StringDrop": StringDrop(value: SuiteValues.string(value))
            case "MethodDrop": MethodDrop()
            case "IndexDrop": IndexDrop()
            case "SequenceDrop": SequenceDrop()
            case "NilDrop": NilDrop()
            case "OpaqueDrop": OpaqueDrop()
            case "NestedDrop": NestedDrop(value: integer ?? 3)
            default: nil
            }
        return drop.map { .drop(AnyLiquidDrop($0)) }
    }
}
