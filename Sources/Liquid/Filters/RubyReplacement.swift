/// The replacement text of Ruby's `sub` and `gsub`, which `replace` and `replace_first` pass on: `\0` and `\&` stand
/// for the match, a backslash before a backtick for the text before it, `\'` for the text after it and `\\` for a
/// backslash. The pattern is plain text, so it has no groups: `\1` to `\9` stand for nothing, and `\k<name>` fails as
/// Ruby fails it, with "undefined group name reference". Any other backslash is kept.
///
/// The replacement is read once, in linear time, into pieces that each write something: escapes that write nothing
/// are dropped and neighbouring literal text is merged, so writing it at every match costs at most what it writes.
/// Writing appends through the filter's text builder, which checks the limit before every append.
struct RubyReplacement {
    private enum Piece {
        case literal([UInt8])
        case match
        case preMatch
        case postMatch
    }

    private enum Escape {
        case piece(Piece)
        case nothing
        case failure(LiquidError)
    }

    private let pieces: [Piece]
    /// The error the replacement raises when it is used, as Ruby raises it only when a match is replaced.
    private let failure: LiquidError?

    init(_ replacement: String) {
        var reader = Reader(bytes: Array(replacement.utf8))
        reader.read()
        pieces = reader.pieces
        failure = reader.failure
    }

    /// Appends the replacement for the match at `range` of `text`, charging the pieces it walks to the call's work
    /// budget.
    func write(into builder: inout FilterTextBuilder, text: [UInt8], match range: Range<Int>, _ run: FilterRun)
        throws
    {
        if let failure {
            throw failure
        }
        try run.budget.charge(pieces.count)
        for piece in pieces {
            switch piece {
            case .literal(let bytes): try builder.append(contentsOf: bytes)
            case .match: try builder.append(contentsOf: text[range])
            case .preMatch: try builder.append(contentsOf: text[..<range.lowerBound])
            case .postMatch: try builder.append(contentsOf: text[range.upperBound...])
            }
        }
    }

    /// Reads a replacement into pieces, merging literal text and dropping what writes nothing.
    private struct Reader {
        let bytes: [UInt8]
        var pieces: [Piece] = []
        var failure: LiquidError?
        private var literal: [UInt8] = []

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        mutating func read() {
            var position = 0
            while position < bytes.count {
                guard bytes[position] == UInt8(ascii: "\\"), let (escape, length) = Self.escape(in: bytes, at: position)
                else {
                    literal.append(bytes[position])
                    position += 1
                    continue
                }
                add(escape)
                position += length
            }
            flushLiteral()
        }

        private mutating func add(_ escape: Escape) {
            switch escape {
            case .piece(.literal(let text)): literal.append(contentsOf: text)
            case .piece(let piece):
                flushLiteral()
                pieces.append(piece)
            case .nothing: break
            case .failure(let error): failure = failure ?? error
            }
        }

        private mutating func flushLiteral() {
            guard !literal.isEmpty else {
                return
            }
            pieces.append(.literal(literal))
            literal = []
        }

        /// The escape at `position` and its length in bytes, or `nil` when the backslash is kept as it is.
        private static func escape(in bytes: [UInt8], at position: Int) -> (Escape, Int)? {
            guard position + 1 < bytes.count else {
                return nil
            }
            switch bytes[position + 1] {
            case UInt8(ascii: "0"), UInt8(ascii: "&"): return (.piece(.match), 2)
            case UInt8(ascii: "`"): return (.piece(.preMatch), 2)
            case UInt8(ascii: "'"): return (.piece(.postMatch), 2)
            case UInt8(ascii: "\\"): return (.piece(.literal([UInt8(ascii: "\\")])), 2)
            case UInt8(ascii: "1")...UInt8(ascii: "9"): return (.nothing, 2)
            case UInt8(ascii: "k"): return namedGroup(in: bytes, at: position)
            default: return nil
            }
        }

        /// `\k<name>`, which names a group a plain pattern does not have, or `nil` when no `<` follows the `k`.
        private static func namedGroup(in bytes: [UInt8], at position: Int) -> (Escape, Int)? {
            guard position + 2 < bytes.count, bytes[position + 2] == UInt8(ascii: "<") else {
                return nil
            }
            guard let close = bytes[(position + 3)...].firstIndex(of: UInt8(ascii: ">")) else {
                return (.failure(FilterError.render("invalid group name reference format")), bytes.count - position)
            }
            let name = TextScanning.text(bytes[(position + 3)..<close])
            return (.failure(FilterError.render("undefined group name reference: \(name)")), close + 1 - position)
        }
    }
}
