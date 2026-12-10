/// A `{% break %}` or `{% continue %}` on its way to the innermost loop.
///
/// When a body that ``RenderContext/render(_:with:)`` renders reaches one, the context holds it in
/// ``RenderContext/interrupt`` and renders no more bodies. A node that is not a loop leaves it there, and it reaches
/// the enclosing `for` once the node returns. A node that is a loop renders its iterations with
/// ``RenderContext/renderIteration(_:with:)``, which handles it as `for` does.
public enum LiquidInterrupt: Sendable, Hashable {
    /// `{% break %}`: the loop stops.
    case `break`
    /// `{% continue %}`: the loop moves to its next element.
    case `continue`
}

extension LiquidInterrupt {
    /// The interrupt a body ended with, or `nil` when it ended normally.
    init?(_ signal: RenderSignal) {
        switch signal {
        case .normal: return nil
        case .break: self = .break
        case .continue: self = .continue
        }
    }

    /// The signal that carries the interrupt to the enclosing loop.
    var signal: RenderSignal {
        switch self {
        case .break: .break
        case .continue: .continue
        }
    }
}
