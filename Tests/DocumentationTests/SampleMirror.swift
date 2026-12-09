/// Whether a documentation sample is mirrored in the test files.
///
/// A sample is mirrored when its lines appear in a test file in the same order and next to each other, once
/// assertions (`#expect`, `#require`, `Issue.record`, including the lines they wrap onto) are left out: a test may
/// check a sample's result between its lines, but may not change them. Indentation, blank lines and `import`
/// statements do not count.
enum SampleMirror {
    /// The lines of the test files that samples are compared with.
    static func comparableTestLines(_ lines: [String]) -> [String] {
        var kept: [String] = []
        var openParentheses = 0
        for line in lines.map(\.trimmingWhitespace) where !line.isEmpty {
            if openParentheses > 0 || isAssertion(line) {
                openParentheses += parenthesisBalance(line)
                continue
            }
            kept.append(line)
        }
        return kept
    }

    /// Whether `sample` appears in `testLines`, which are already comparable.
    static func contains(_ testLines: [String], _ sample: CodeSample) -> Bool {
        let wanted = sample.comparableLines
        guard !wanted.isEmpty, wanted.count <= testLines.count else {
            return wanted.isEmpty
        }
        return (0...(testLines.count - wanted.count)).contains { start in
            testLines[start..<(start + wanted.count)].elementsEqual(wanted)
        }
    }

    /// Opening minus closing parentheses on `line`, outside string literals.
    static func parenthesisBalance(_ line: String) -> Int {
        var balance = 0
        var inString = false
        var escaped = false
        for character in line {
            if escaped {
                escaped = false
                continue
            }
            switch character {
            case "\\" where inString: escaped = true
            case "\"": inString.toggle()
            case "(" where !inString: balance += 1
            case ")" where !inString: balance -= 1
            default: break
            }
        }
        return balance
    }

    private static func isAssertion(_ line: String) -> Bool {
        ["#expect(", "#require(", "Issue.record("].contains { line.contains($0) }
    }
}
