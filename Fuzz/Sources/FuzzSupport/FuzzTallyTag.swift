import Liquid

/// `{% tally %}`: a custom tag that counts its runs in a register and writes the count, so that the fuzzers check a
/// custom tag's registers start fresh in every render.
struct FuzzTallyTag: LiquidTag {
    static let name = "tally"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            let count = (context[register: "tally"] as? Int) ?? 0
            context[register: "tally"] = count + 1
            try context.write(.int(count + 1))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node()
    }
}
