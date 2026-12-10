import Liquid

/// Parts a node handed over at parse time, for a ``ForeignPartsBlock`` parsed later in the same task to take.
final class PartsStash: @unchecked Sendable {
    /// The stash of the current task, if a test set one.
    @TaskLocal static var current: PartsStash?

    /// The parts kept last. Only the task that set ``current`` reads and writes them.
    var parts: (LiquidExpression, LiquidBody)?
}
