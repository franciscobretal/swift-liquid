import Benchmark
import ComparisonSupport
import ThorFuchsAdapter

let benchmarks: @Sendable () -> Void = {
    EngineRegistration.register(SwiftLiquidEngine.self) { try SwiftLiquidEngine() }
    EngineRegistration.register(ThorFuchsEngine.self) { try ThorFuchsEngine() }
}
