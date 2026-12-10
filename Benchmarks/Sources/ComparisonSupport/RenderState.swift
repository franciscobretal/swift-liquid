/// What a render benchmark measures from: an engine and a workload it has parsed.
struct RenderState<Engine: ComparedEngine>: Sendable {
    let engine: Engine
    let parsed: Engine.Parsed
}
