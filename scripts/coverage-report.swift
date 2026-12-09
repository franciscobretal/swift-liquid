// Reads the llvm-cov JSON export SwiftPM writes and reports coverage of the
// files under a source root. Called by scripts/coverage.
import Foundation

struct Counts { var count = 0; var covered = 0 }

func percent(_ counts: Counts) -> Double {
    counts.count == 0 ? 100 : Double(counts.covered) * 100 / Double(counts.count)
}

func counts(_ summary: [String: Any]?, _ key: String) -> Counts {
    let entry = summary?[key] as? [String: Any]
    return Counts(count: entry?["count"] as? Int ?? 0, covered: entry?["covered"] as? Int ?? 0)
}

func option(_ name: String, in arguments: [String]) -> String? {
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
    return arguments[index + 1]
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("coverage: \(message)\n".utf8))
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count >= 3 else { fail("usage: coverage-report.swift <codecov.json> <source root> [options]") }
let sourceRoot = arguments[2]

guard let data = FileManager.default.contents(atPath: arguments[1]),
      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let exports = root["data"] as? [[String: Any]],
      let files = exports.first?["files"] as? [[String: Any]]
else { fail("cannot read \(arguments[1])") }

let sources = files.filter { ($0["filename"] as? String)?.hasPrefix(sourceRoot) == true }
guard !sources.isEmpty else { fail("no files under \(sourceRoot) in the coverage data") }

var lines = Counts()
var regions = Counts()
var rows: [(String, Counts, Counts)] = []
for file in sources {
    let summary = file["summary"] as? [String: Any]
    let fileLines = counts(summary, "lines")
    let fileRegions = counts(summary, "regions")
    lines.count += fileLines.count; lines.covered += fileLines.covered
    regions.count += fileRegions.count; regions.covered += fileRegions.covered
    let name = String((file["filename"] as? String ?? "").dropFirst(sourceRoot.count))
    rows.append((name, fileLines, fileRegions))
}

func format(_ value: Double) -> String { String(format: "%.2f %%", value) }

if arguments.contains("--files") {
    for (name, fileLines, fileRegions) in rows.sorted(by: { percent($0.1) < percent($1.1) }) {
        print("\(format(percent(fileLines)).padding(toLength: 10, withPad: " ", startingAt: 0)) lines  "
            + "\(format(percent(fileRegions)).padding(toLength: 10, withPad: " ", startingAt: 0)) regions  \(name)")
    }
}

let linePercent = percent(lines)
let regionPercent = percent(regions)
print("Sources/: lines \(format(linePercent)) (\(lines.covered)/\(lines.count)), "
    + "regions \(format(regionPercent)) (\(regions.covered)/\(regions.count))")

if let summaryPath = option("--summary", in: arguments),
   let handle = FileHandle(forWritingAtPath: summaryPath) {
    handle.seekToEndOfFile()
    handle.write(Data("""
        ### Coverage of Sources/

        | | Covered | Total | % |
        |---|---|---|---|
        | Lines | \(lines.covered) | \(lines.count) | \(format(linePercent)) |
        | Regions | \(regions.covered) | \(regions.count) | \(format(regionPercent)) |

        """.utf8))
}

var failed = false
if let minimum = option("--min-lines", in: arguments).flatMap(Double.init), linePercent < minimum {
    FileHandle.standardError.write(Data("coverage: lines \(format(linePercent)) is below the floor of \(minimum) %\n".utf8))
    failed = true
}
if let minimum = option("--min-regions", in: arguments).flatMap(Double.init), regionPercent < minimum {
    FileHandle.standardError.write(Data("coverage: regions \(format(regionPercent)) is below the floor of \(minimum) %\n".utf8))
    failed = true
}
exit(failed ? 1 : 0)
