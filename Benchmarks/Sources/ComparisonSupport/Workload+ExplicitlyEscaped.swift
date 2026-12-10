import Foundation
import LiquidWorkloads

extension Workload {
    /// The workload as the engines without automatic escaping run it: every output of the output-heavy page is
    /// escaped by a filter, so every engine does the same work.
    public var explicitlyEscaped: Workload {
        guard name == Workloads.outputHeavy.name else {
            return self
        }
        return Workload(
            name: name, summary: summary, source: source.replacingOccurrences(of: " }}", with: " | escape }}"),
            partials: partials, rendersToo: rendersToo)
    }
}
