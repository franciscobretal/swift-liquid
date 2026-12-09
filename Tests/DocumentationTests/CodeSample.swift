/// A fenced Swift code block found in the documentation.
struct CodeSample: CustomStringConvertible {
    /// The file the block is in, relative to the package root.
    let file: String
    /// The line of the opening fence, counted from 1.
    let line: Int
    /// The lines between the fences, as written.
    let lines: [String]
    /// Why the block is not compiled by a test, from an `<!-- untested: reason -->` comment on the line before the
    /// fence, or `nil` when it must be.
    let untestedReason: String?

    /// The lines a test must contain, in order: trimmed, without blank lines or `import` statements, which a test
    /// file states once at its top.
    var comparableLines: [String] {
        lines.map { $0.trimmingWhitespace }.filter { !$0.isEmpty && !$0.hasPrefix("import ") }
    }

    var description: String {
        "\(file):\(line): \(comparableLines.first ?? "(empty)")"
    }
}

extension String {
    /// The string without leading and trailing spaces and tabs.
    var trimmingWhitespace: String {
        let characters = Array(self)
        guard let first = characters.firstIndex(where: { $0 != " " && $0 != "\t" }),
            let last = characters.lastIndex(where: { $0 != " " && $0 != "\t" })
        else {
            return ""
        }
        return String(characters[first...last])
    }
}
