import Benchmark
import ComparisonSupport
import RhoeLiquidAdapter

let benchmarks: @Sendable () -> Void = {
    EngineRegistration.register(SwiftLiquidEngine.self) { try SwiftLiquidEngine() }
    EngineRegistration.register(RhoeLiquidEngine.self) { try RhoeLiquidEngine() }
}
