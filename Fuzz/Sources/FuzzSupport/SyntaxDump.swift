import Liquid

/// A template's tree written out through the public walk, so two parses can be compared.
public struct SyntaxDump: TemplateVisitor {
    /// One line per node visited and left.
    public private(set) var lines: [String] = []

    /// The dump of `template`.
    public static func of(_ template: Template) -> [String] {
        var dump = SyntaxDump()
        template.walk(&dump)
        return dump.lines
    }

    /// Writes the node.
    public mutating func visit(_ node: SyntaxNode) -> VisitAction {
        let options = node.options.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        lines.append(
            "\(node.kind) \(node.name ?? "-") \(node.location) \(node.text.map { "\($0.utf8.count)" } ?? "-") "
                + "\(node.variableName ?? "-") \(node.expressions) \(options) \(String(describing: node.partial))")
        return .visitChildren
    }

    /// Marks the node's end.
    public mutating func leave(_ node: SyntaxNode) {
        lines.append("end \(node.kind)")
    }
}
