/// The tag names the parser knows, recognised from bytes without allocating.
enum TagKeyword: String, CaseIterable {
    case assign, capture, cycle, decrement, echo, ifchanged, include, increment, render, tablerow, unless
    case caseTag = "case"
    case forTag = "for"
    case breakTag = "break"
    case continueTag = "continue"
    case ifTag = "if"
    case inlineComment = "#"
    case elseTag = "else"
    case elsif, when
    case endif, endunless, endcase, endfor, endtablerow, endcapture, endifchanged

    /// The keywords' spellings, grouped by length, so classifying a name compares it with words of its length only.
    private static let byLength: [[(keyword: TagKeyword, bytes: [UInt8])]] = {
        let spelled = allCases.map { (keyword: $0, bytes: Array($0.rawValue.utf8)) }
        let longest = spelled.map(\.bytes.count).max() ?? 0
        return (0...longest).map { length in spelled.filter { $0.bytes.count == length } }
    }()

    static func classify(_ range: Range<Int>, in source: [UInt8]) -> TagKeyword? {
        guard range.count < byLength.count else {
            return nil
        }
        return byLength[range.count].first { source[range].elementsEqual($0.bytes) }?.keyword
    }
}
