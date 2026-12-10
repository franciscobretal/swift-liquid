/// A node of a parsed template, as a ``TemplateVisitor`` sees it: text, an output, a tag, or a clause of a block.
///
/// The syntax tree itself is internal, so that it can change without breaking hosts. A node shows what checks need
/// from it: its kind and name, where it is, the expressions it evaluates, and for a custom tag, the host's own
/// ``LiquidNode``. Its children are visited after it, a block's clauses among them: an `if` node's children are the
/// nodes of its first branch, then an `elsif` or `else` clause node for each other branch, holding the branch's
/// nodes.
public struct SyntaxNode: Sendable {
    /// Whether the node is text, an output, a tag or a clause.
    public let kind: Kind
    /// The tag's or clause's name, such as `for`, `elsif` or the name of a custom tag; `nil` for text and output.
    public let name: String?
    /// Where the node starts.
    public let location: TemplateLocation
    let element: SyntaxElement

    init(_ element: SyntaxElement, location: TemplateLocation) {
        self.element = element
        self.location = location
        switch element {
        case .clause(let clause):
            (kind, name) = (.clause, clause.name)
        case .node(.text):
            (kind, name) = (.text, nil)
        case .node(.output):
            (kind, name) = (.output, nil)
        case .node(let node):
            (kind, name) = (.tag, node.tagName)
        }
    }

    /// The expressions the node evaluates itself, in order, apart from named options: an output's value, an `if`'s
    /// or `elsif`'s condition, a loop's collection, a `when`'s values, `cycle`'s values, a partial's computed name,
    /// bound value and arguments, or the expressions a custom tag's parsers read from the tag's markup (those read
    /// from a clause's markup are on the clause's node). Expressions of child nodes are not included.
    public var expressions: [ExpressionSummary] {
        switch element {
        case .node(let node): node.positionalExpressions.map(\.summary)
        case .clause(let clause): clause.expressions.map(\.summary)
        }
    }

    /// The named options the node evaluates, by name: `limit` and `offset` of `for`; `cols`, `limit` and `offset`
    /// of `tablerow`; and `group`, the group name of `cycle`. Empty for other nodes.
    public var options: [String: ExpressionSummary] {
        guard case .node(let node) = element else {
            return [:]
        }
        return Dictionary(node.options.map { ($0.name, ExpressionSource.expression($0.value).summary) }) { $1 }
    }

    /// The partial a `render` or `include` tag names, with what it passes; `nil` for other nodes.
    public var partial: PartialReference? {
        switch element {
        case .node(.render(let partial)): PartialReference(partial, kind: .render, location: location)
        case .node(.include(let partial)): PartialReference(partial, kind: .include, location: location)
        default: nil
        }
    }

    /// The text of a text node, or the body of a `raw` tag.
    public var text: String? {
        switch element {
        case .node(.text(let text, _)), .node(.raw(let text, _)): text
        default: nil
        }
    }

    /// The variable the tag names to set: the variable of `assign` and `capture`, the loop variable of `for` and
    /// `tablerow`, the counter of `increment` and `decrement`, and the `as` alias of `render` and `include`.
    public var variableName: String? {
        guard case .node(let node) = element else {
            return nil
        }
        return node.variableName
    }

    /// The node a custom tag's ``LiquidTag/parse(_:)`` returned, to cast to its own type; `nil` for other nodes.
    public var customNode: (any LiquidNode)? {
        guard case .node(.custom(let custom)) = element else {
            return nil
        }
        return custom.node
    }
}
