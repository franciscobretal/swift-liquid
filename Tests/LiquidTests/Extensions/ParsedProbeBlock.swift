import Liquid

/// `{% probe_parsed %}…{% endprobe_parsed %}`: the parsed counterpart of ``VerbatimProbeBlock``.
struct ParsedProbeBlock: LiquidBlock {
    static let name = "probe_parsed"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        VerbatimProbeBlock.Node(name: parser.name, verbatimBody: parser.verbatimBody)
    }
}
