/// What a `for` tag does once its collection is known.
enum LoopStart {
    /// Iterate.
    case loop(LoopRun)
    /// Render the `else` body, or nothing.
    case otherwise([Node]?)
}
