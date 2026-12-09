/// A block on the parser's stack and the body it is currently collecting.
struct OpenBlock {
    var builder: any BlockBuilder
    var body = ParsedBody()
}
