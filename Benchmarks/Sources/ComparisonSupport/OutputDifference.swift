/// Where two outputs first differ, in a line short enough for a table.
public enum OutputDifference {
    /// Describes `output` against `expected`, or returns `nil` when they are the same.
    ///
    /// - Parameters:
    ///   - output: The other engine's output.
    ///   - expected: This library's output.
    /// - Returns: The sizes and an excerpt of each around the first differing byte, or `nil`.
    public static func between(_ output: String, _ expected: String) -> String? {
        guard output != expected else {
            return nil
        }
        let common = zip(output.utf8, expected.utf8).prefix { $0 == $1 }.count
        let start = max(0, common - 20)
        let excerpt = String(decoding: output.utf8.dropFirst(start).prefix(60), as: UTF8.self)
        let wanted = String(decoding: expected.utf8.dropFirst(start).prefix(60), as: UTF8.self)
        let sizes = "\(output.utf8.count) bytes for \(expected.utf8.count)"
        let text = "\(sizes), from byte \(common): `\(excerpt)` for `\(wanted)`"
        return text.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "⏎")
            .split(separator: "|", omittingEmptySubsequences: false).joined(separator: "\\|")
    }
}
