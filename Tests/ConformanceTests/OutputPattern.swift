import Foundation

/// The regular expressions some liquid-spec cases check their output against, for output that changes, such as
/// the current year. They come from the vendored suite, never from a template or its data.
enum OutputPattern {
    /// Whether `pattern` finds a match in `output`; `false` when it is not a valid expression.
    static func matches(_ pattern: String, _ output: String) -> Bool {
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return false
        }
        let range = NSRange(output.startIndex..<output.endIndex, in: output)
        return expression.firstMatch(in: output, range: range) != nil
    }
}
