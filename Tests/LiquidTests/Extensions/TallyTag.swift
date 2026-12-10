import Liquid

/// `{% tally %}`: counts its runs in a register, starting from the host's `tally_start` register, and writes the
/// count.
struct TallyTag: LiquidTag {
    static let name = "tally"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            let count = (context[register: "tally"] as? Int) ?? (context[register: "tally_start"] as? Int) ?? 0
            context[register: "tally"] = count + 1
            try context.write(.int(count + 1))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node()
    }
}
