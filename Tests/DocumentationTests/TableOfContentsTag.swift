import Liquid

struct TableOfContentsTag: LiquidTag {
    static let name = "toc"

    struct Node: LiquidNode {
        let depth: Int

        func render(into context: inout RenderContext) throws {
            try context.write(.safe("<ol data-depth=\"\(depth)\"></ol>"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let words = parser.markup.split(separator: " ")
        guard words.isEmpty || (words.count == 1 && Int(words[0]) != nil) else {
            throw LiquidError(
                kind: .syntax, message: "toc takes a heading depth, such as {% toc 2 %}", location: parser.location)
        }
        return Node(depth: words.first.flatMap { Int($0) } ?? 3)
    }
}
