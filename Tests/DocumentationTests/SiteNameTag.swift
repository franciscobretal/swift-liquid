import Liquid

struct SiteNameTag: LiquidTag {
    static let name = "site_name"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            let name = context[register: "site_name"] as? String ?? ""
            try context.write(.string(name))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return Node()
    }
}
