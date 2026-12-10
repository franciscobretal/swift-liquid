extension PartialReference {
    /// The reference a `render` or `include` tag makes.
    init(_ node: PartialNode, kind: Kind, location: TemplateLocation) {
        self.kind = kind
        switch node.name {
        case .literal(let name): self.name = name
        case .dynamic: self.name = nil
        }
        switch node.binding {
        case .with(let value)?: binding = .with(ExpressionSource.expression(value).summary)
        case .for(let value)?: binding = .for(ExpressionSource.expression(value).summary)
        case nil: binding = nil
        }
        alias = node.alias
        arguments = node.arguments.map { Argument(name: $0.name, value: ExpressionSource.expression($0.value).summary) }
        self.location = location
    }
}
