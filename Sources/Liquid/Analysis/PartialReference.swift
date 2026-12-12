/// A `render` or `include` tag: which partial it names and what it passes, so that a host can check them against
/// what the partial expects.
public struct PartialReference: Sendable, Hashable {
    /// `render` or `include`.
    public let kind: Kind
    /// The partial's name, or `nil` when `include` computes it when rendering, as in `{% include handle %}`.
    public let name: String?
    /// `with value` or `for collection`, if given.
    public let binding: Binding?
    /// The name given with `as`, if any.
    public let alias: String?
    /// The keyword arguments, in the order written.
    public let arguments: [Argument]
    /// The tag in the template.
    public let location: TemplateLocation
}

extension PartialReference: UniqueKeyed {
    func write(into key: inout UniqueKey) {
        switch kind {
        case .render: key.tag("r")
        case .include: key.tag("i")
        }
        key.write(name)
        switch binding {
        case .with(let value)?:
            key.tag("w")
            key.write(value)
        case .for(let value)?:
            key.tag("f")
            key.write(value)
        case nil:
            key.tag("n")
        }
        key.write(alias)
        key.write(arguments.count)
        for argument in arguments {
            key.write(argument.name)
            key.write(argument.value)
        }
        key.write(location)
    }
}
