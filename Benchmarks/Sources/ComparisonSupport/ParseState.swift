/// What a parse benchmark measures from: an engine and a workload prepared for it.
struct ParseState<Engine: ComparedEngine>: Sendable {
    let engine: Engine
    let source: Engine.Source
}
