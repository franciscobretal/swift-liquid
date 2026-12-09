/// What a `cycle` tag keeps its position under.
enum CycleKey: Hashable {
    /// `{% cycle group: … %}`: the group's value, as the kind of value it is and its text, so that `1` and `'1'`
    /// stay apart as they do as Ruby hash keys.
    case group(kind: Int, text: String)
    /// A cycle without a group whose values are all literals: the text of those values, shared by every such cycle.
    case literals(String)
    /// Any other cycle without a group: the template and offset of the tag, its own.
    case tag(template: String, offset: Int)
}
