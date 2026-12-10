import Liquid
import LiquidWorkloads

/// What a render benchmark measures from: a parsed workload and the catalog's globals.
struct RenderState: Sendable {
    let prepared: PreparedWorkload
    let globals: [String: LiquidValue]
}
