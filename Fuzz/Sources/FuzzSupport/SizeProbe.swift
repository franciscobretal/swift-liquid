import Foundation
import Liquid

/// A filter that checks every string it sees is no larger than a render may build, and returns it unchanged.
///
/// A render builds strings with `assign`, `capture` and filters, each bounded by ``LiquidLimits/maxAssignBytes``;
/// other strings come from the data, whose longest is ``HostileData/longestString``, or from the source, whose size
/// is bounded when it is parsed. A larger string was built past the limit without the limit stopping it.
enum SizeProbe {
    static func filter(sourceBytes: Int) -> Filter {
        Filter(name: "probe") { input, _, context in
            let bound = max(context.limits.maxAssignBytes, HostileData.longestString, sourceBytes)
            if case .string(let text) = input {
                Invariant.check(text.utf8.count <= bound, "a string of \(text.utf8.count) bytes, over \(bound)")
            }
            if case .safe(let text) = input {
                Invariant.check(text.utf8.count <= bound, "a string of \(text.utf8.count) bytes, over \(bound)")
            }
            return input
        }
    }

    /// `source` with every output piped through the probe.
    static func instrument(_ source: String) -> String {
        source.replacingOccurrences(of: "-}}", with: " | probe -}}")
            .replacingOccurrences(of: " }}", with: " | probe }}")
    }
}
