import Benchmark
import LiquidWorkloads

/// Registers the comparison benchmarks: every workload, parsed and rendered, on each engine.
public enum EngineRegistration {
    /// The configuration every comparison benchmark runs with; the same as the regression benchmarks'.
    public static let configuration = Benchmark.Configuration(
        metrics: [.wallClock, .cpuTotal, .instructions, .mallocCountTotal, .peakMemoryResident],
        warmupIterations: 2,
        maxDuration: .seconds(2),
        maxIterations: 200
    )

    /// Registers every workload the engine supports, parsed and rendered. Each render's setup compares the output
    /// with this library's and fails the benchmark when it differs, so a different page is never timed.
    ///
    /// - Parameters:
    ///   - engine: The engine's type.
    ///   - makeEngine: Builds the engine, with the catalog loaded, in each benchmark's setup.
    public static func register<Engine: ComparedEngine>(
        _ engine: Engine.Type, _ makeEngine: @escaping @Sendable () throws -> Engine
    ) {
        Benchmark.defaultConfiguration = configuration
        for workload in Workloads.all where Engine.unsupported(workload) == nil {
            let escaped = workload.explicitlyEscaped
            registerParse(escaped, makeEngine)
            if workload.rendersToo {
                registerRender(escaped, makeEngine)
            }
        }
    }

    private static func registerParse<Engine: ComparedEngine>(
        _ workload: Workload, _ makeEngine: @escaping @Sendable () throws -> Engine
    ) {
        Benchmark("\(workload.name).parse.\(Engine.name)") { (benchmark, state: ParseState<Engine>) async throws in
            for _ in benchmark.scaledIterations {
                blackHole(try await state.engine.parse(state.source))
            }
        } setup: {
            let engine = try makeEngine()
            return ParseState(engine: engine, source: try engine.source(for: workload))
        }
    }

    private static func registerRender<Engine: ComparedEngine>(
        _ workload: Workload, _ makeEngine: @escaping @Sendable () throws -> Engine
    ) {
        Benchmark("\(workload.name).render.\(Engine.name)") { (benchmark, state: RenderState<Engine>) async throws in
            for _ in benchmark.scaledIterations {
                blackHole(try await state.engine.render(state.parsed))
            }
        } setup: {
            let engine = try makeEngine()
            let parsed = try await engine.parse(try engine.source(for: workload))
            let output = try await engine.render(parsed)
            let reference = try SwiftLiquidEngine()
            let expected = try await reference.render(try await reference.parse(try reference.source(for: workload)))
            if let difference = OutputDifference.between(output, expected) {
                throw ComparisonError.outputDiffers(difference)
            }
            return RenderState(engine: engine, parsed: parsed)
        }
    }
}
