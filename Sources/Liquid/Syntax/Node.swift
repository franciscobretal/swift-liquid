/// A node of a template's syntax tree.
///
/// Standard tags are cases rather than protocol conformances, so the renderer dispatches with one switch. Text and
/// outputs, which make up most of a template, are stored inline; the larger payloads of block tags are boxed, so an
/// array of nodes stays compact. Comments, `doc` blocks and inline comments render nothing and are not kept.
package enum Node: Sendable {
    /// Literal text, written verbatim, and its offset.
    case text(String, offset: Int)
    /// `{{ value | filters }}`.
    case output(OutputNode)
    /// `{% echo value | filters %}`.
    case echo(OutputNode)
    /// `{% increment name %}`.
    case increment(CounterNode)
    /// `{% decrement name %}`.
    case decrement(CounterNode)
    /// `{% break %}`, at its offset.
    case `break`(Int)
    /// `{% continue %}`, at its offset.
    case `continue`(Int)
    /// `{% raw %}…{% endraw %}`: its body, written verbatim, and the tag's offset.
    case raw(String, offset: Int)
    /// `{% liquid %}`: its lines, parsed as tags, and the tag's offset.
    case liquid([Node], offset: Int)
    /// `{% ifchanged %}…{% endifchanged %}`, and the tag's offset.
    case ifchanged([Node], offset: Int)
    /// `{% assign name = value | filters %}`.
    indirect case assign(AssignNode)
    /// `{% capture name %}…{% endcapture %}`.
    indirect case capture(CaptureNode)
    /// `{% if %}…{% elsif %}…{% else %}…{% endif %}`.
    indirect case `if`(ConditionalNode)
    /// `{% unless %}…{% endunless %}`: like `if`, with the first condition negated.
    indirect case unless(ConditionalNode)
    /// `{% case %}{% when %}…{% else %}…{% endcase %}`.
    indirect case `case`(CaseNode)
    /// `{% for item in collection %}…{% else %}…{% endfor %}`.
    indirect case `for`(ForNode)
    /// `{% cycle 'a', 'b' %}`.
    indirect case cycle(CycleNode)
    /// `{% tablerow item in collection %}…{% endtablerow %}`.
    indirect case tablerow(TablerowNode)
    /// `{% render 'name' %}`.
    indirect case render(PartialNode)
    /// `{% include 'name' %}`.
    indirect case include(PartialNode)
    /// A node a custom tag or block produced.
    indirect case custom(CustomNode)
}
