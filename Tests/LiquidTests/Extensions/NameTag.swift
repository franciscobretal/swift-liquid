import Liquid

/// `{% name_of %}`: writes the name it was written with, to show which of its names a tag was registered under.
struct NameTag: LiquidTag {
    static let name = "name_of"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return VerbatimProbeBlock.Node(name: parser.name, verbatimBody: parser.verbatimBody)
    }
}
