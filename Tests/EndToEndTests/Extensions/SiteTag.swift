import Liquid

/// `{% site %}`: writes the site's name, which the host passes per render in the `site_name` register.
struct SiteTag: LiquidTag {
    static let name = "site"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            guard let name = context[register: "site_name"] as? String else {
                throw LiquidError(kind: .render, message: "no site name", location: nil)
            }
            try context.write(.string(name))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return Node()
    }
}
