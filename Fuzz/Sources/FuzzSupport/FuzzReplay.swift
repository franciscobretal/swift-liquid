import Foundation

/// Runs a harness over saved inputs, outside libFuzzer: each file named on the command line, and each file in each
/// directory named.
public enum FuzzReplay {
    /// Runs `harness` on every input the command line names, and prints how many ran.
    public static func run(_ harness: ([UInt8]) -> Void) throws {
        var count = 0
        for path in CommandLine.arguments.dropFirst() {
            for file in try files(at: path) {
                harness(Array(try Data(contentsOf: file)))
                count += 1
            }
        }
        print("\(count) inputs ran without breaking an invariant")
    }

    private static func files(at path: String) throws -> [URL] {
        let url = URL(fileURLWithPath: path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return [url]
        }
        return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            .filter { !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.path < $1.path }
    }
}
