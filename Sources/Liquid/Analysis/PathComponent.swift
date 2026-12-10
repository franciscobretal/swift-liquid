/// One step of a ``VariableLookup``: the variable's name, then each key or index read after it.
///
/// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
public enum PathComponent: Sendable, Hashable {
    /// A name known when the template was parsed: the variable in `product`, or a key in `.title` and
    /// `["title"]`. `size`, `first` and `last` are keys too.
    case key(String)
    /// An index known when the template was parsed, as in `[0]` or `[-1]`.
    case index(Int)
    /// A key or index computed when rendering, as in `[handle]`. The variables the computation reads are reported
    /// on their own.
    case dynamic
}
