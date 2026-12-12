/// A tag a template uses, standard or custom, and where.
///
/// Clauses such as `else`, `elsif` and `when` are part of their tag and are not listed on their own. Comments leave
/// nothing in a parsed template, so they are not listed either.
public struct TagReference: Sendable, Hashable {
    /// The tag's name, such as `for` or the name of a custom tag.
    public let name: String
    /// The tag in the template.
    public let location: TemplateLocation
}

extension TagReference: UniqueKeyed {
    func write(into key: inout UniqueKey) {
        key.write(name)
        key.write(location)
    }
}
