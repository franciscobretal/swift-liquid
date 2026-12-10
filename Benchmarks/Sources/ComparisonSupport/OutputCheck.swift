import LiquidWorkloads

/// Renders every workload on an engine and on this library, and reports what the engine cannot run and where its
/// output differs. The render benchmarks make the same comparison in their setup and refuse to time a different page.
public enum OutputCheck {
    /// Prints one line per workload: unsupported, failed, or the output size and whether it matches this library's.
    ///
    /// - Parameter engine: The engine to check.
    /// - Throws: An error when this library cannot set up the catalog.
    public static func run<Engine: ComparedEngine>(_ engine: Engine) async throws {
        let reference = try SwiftLiquidEngine()
        print("| Workload | \(Engine.name) |")
        print("|---|---|")
        for workload in Workloads.all {
            let verdict = await check(workload, on: engine, against: reference)
            print("| \(workload.name) | \(verdict) |")
        }
    }

    private static func check<Engine: ComparedEngine>(
        _ workload: Workload, on engine: Engine, against reference: SwiftLiquidEngine
    ) async -> String {
        if let reason = Engine.unsupported(workload) {
            return "not run: \(reason)"
        }
        do {
            guard workload.rendersToo else {
                _ = try await engine.parse(try engine.source(for: workload.explicitlyEscaped))
                return "parses"
            }
            let output = try await engine.output(of: workload)
            let expected = try await reference.output(of: workload)
            return OutputDifference.between(output, expected).map { "differs: \($0)" }
                ?? "\(output.utf8.count) bytes, same output"
        } catch {
            return "fails: \(String(describing: error).prefix(160))"
        }
    }
}
