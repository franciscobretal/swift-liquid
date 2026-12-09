import Foundation

/// Finds the Swift code samples in the README, the DocC catalog and the `///` comments of `Sources/`.
enum SampleExtractor {
    /// The package root, three levels above this file.
    static let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Every documentation file that may hold samples, relative to the package root.
    static func documentationFiles() throws -> [String] {
        let catalog = "Sources/Liquid/Liquid.docc"
        let articles = try FileManager.default.contentsOfDirectory(atPath: path(catalog))
            .filter { $0.hasSuffix(".md") }
            .sorted()
            .map { "\(catalog)/\($0)" }
        return ["README.md"] + articles
    }

    /// Every Swift source file of the library, relative to the package root.
    static func sourceFiles() throws -> [String] {
        let enumerator = FileManager.default.enumerator(atPath: path("Sources/Liquid"))
        let files = (enumerator?.allObjects as? [String]) ?? []
        return files.filter { $0.hasSuffix(".swift") }.sorted().map { "Sources/Liquid/\($0)" }
    }

    /// The Swift samples in every documentation file and in every `///` comment.
    static func allSamples() throws -> [CodeSample] {
        let documents = try documentationFiles().flatMap { file in
            samples(in: try lines(of: file), file: file)
        }
        let comments = try sourceFiles().flatMap { file in
            samples(in: try lines(of: file).map(documentationText), file: file)
        }
        return documents + comments
    }

    /// The lines of each Swift test file of this target, which samples are looked up in.
    static func testFiles() throws -> [[String]] {
        let directory = "Tests/DocumentationTests"
        let files = try FileManager.default.contentsOfDirectory(atPath: path(directory))
            .filter { $0.hasSuffix(".swift") }
            .sorted()
        return try files.map { try lines(of: "\(directory)/\($0)") }
    }

    /// The fenced ```` ```swift ```` blocks of `lines`.
    static func samples(in lines: [String], file: String) -> [CodeSample] {
        var samples: [CodeSample] = []
        var index = 0
        while index < lines.count {
            guard lines[index].trimmingWhitespace == "```swift" else {
                index += 1
                continue
            }
            let end = lines[(index + 1)...].firstIndex { $0.trimmingWhitespace == "```" } ?? lines.count
            let reason = index > 0 ? untestedReason(lines[index - 1]) : nil
            samples.append(
                CodeSample(file: file, line: index + 1, lines: Array(lines[(index + 1)..<end]), untestedReason: reason))
            index = end + 1
        }
        return samples
    }

    /// The reason in an `<!-- untested: reason -->` comment, or `nil` when `line` is not one.
    static func untestedReason(_ line: String) -> String? {
        let trimmed = line.trimmingWhitespace
        let prefix = "<!-- untested:"
        guard trimmed.hasPrefix(prefix), trimmed.hasSuffix("-->") else {
            return nil
        }
        return String(trimmed.dropFirst(prefix.count).dropLast(3)).trimmingWhitespace
    }

    /// The text of a `///` comment line, or an empty line for code, so fences only match inside comments.
    static func documentationText(_ line: String) -> String {
        let trimmed = line.trimmingWhitespace
        guard trimmed.hasPrefix("///") else {
            return ""
        }
        return String(trimmed.dropFirst(3))
    }

    private static func lines(of file: String) throws -> [String] {
        try String(contentsOfFile: path(file), encoding: .utf8).components(separatedBy: "\n")
    }

    private static func path(_ relative: String) -> String {
        packageRoot.appendingPathComponent(relative).path
    }
}
