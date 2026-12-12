import Benchmark
import Liquid
import LiquidWorkloads

// Allocation counts do not depend on the machine or its load, so CI holds them to the stored thresholds (checked at
// p90, where `thresholds check` looks). Time is only compared with main on the same runner, with room for noise.
let tolerances: [BenchmarkMetric: BenchmarkThresholds] = [
    .mallocCountTotal: .init(relative: [.p90: 1.0]),
    .wallClock: .init(relative: [.p50: 25.0]),
    .instructions: .init(relative: [.p50: 2.0]),
]

let benchmarks: @Sendable () -> Void = {
    Benchmark.defaultConfiguration = .init(
        metrics: [.wallClock, .cpuTotal, .instructions, .mallocCountTotal, .peakMemoryResident],
        warmupIterations: 2,
        maxDuration: .seconds(2),
        maxIterations: 200,
        thresholds: tolerances
    )

    for workload in Workloads.all {
        registerParse(workload)
        registerAnalyze(workload)
        if workload.rendersToo {
            registerRender(workload)
        }
    }
    registerDecode()
}

func registerParse(_ workload: Workload) {
    Benchmark("\(workload.name).parse") { (benchmark, prepared: PreparedWorkload) in
        for _ in benchmark.scaledIterations {
            blackHole(try prepared.parse())
        }
    } setup: {
        try PreparedWorkload(workload)
    }
}

func registerAnalyze(_ workload: Workload) {
    Benchmark("\(workload.name).analyze") { (benchmark, prepared: PreparedWorkload) in
        for _ in benchmark.scaledIterations {
            blackHole(prepared.analyze())
        }
    } setup: {
        try PreparedWorkload(workload)
    }
}

func registerRender(_ workload: Workload) {
    Benchmark("\(workload.name).render") { (benchmark, state: RenderState) in
        for _ in benchmark.scaledIterations {
            blackHole(try state.prepared.render(state.globals))
        }
    } setup: {
        let prepared = try PreparedWorkload(workload)
        let globals = try CatalogDecoder.globals(from: Catalog.json)
        // Rendered once outside the measurement, so a template that fails is reported rather than timed.
        _ = try prepared.render(globals)
        return RenderState(prepared: prepared, globals: globals)
    }
}

func registerDecode() {
    Benchmark("catalog-json.decode") { (benchmark, json: String) in
        for _ in benchmark.scaledIterations {
            blackHole(try CatalogDecoder.globals(from: json))
        }
    } setup: {
        Catalog.json
    }
}
