/// A filter a template applies, and where.
public struct FilterReference: Sendable, Hashable {
    /// The filter's name.
    public let name: String
    /// The filter's name in the template.
    public let location: TemplateLocation
}

extension FilterReference: UniqueKeyed {
    func write(into key: inout UniqueKey) {
        key.write(name)
        key.write(location)
    }
}
