/// Where an entry of an analysis is: its location, and the number the walk gives the name of the template it is in,
/// so that telling entries apart writes that number rather than the name, which may be as long as a source.
struct Place {
    let location: TemplateLocation
    /// The same for every template of the same name, as ``SyntaxWalker/place(at:template:)`` numbers them.
    let name: Int
}
