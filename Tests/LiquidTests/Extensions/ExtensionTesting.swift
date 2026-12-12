import Liquid
import LiquidTestSupport

/// Environments with the test tags, rendering as Shopify does unless told otherwise.
enum ExtensionTesting {
    static let tags: [any LiquidTag.Type] = [
        LoudTag.self, RepeatBlock.self, OnlyIfBlock.self, SetTag.self, LoudBlock.self, TallyTag.self, HostileTag.self,
        ComponentTag.self, LayoutBlock.self, HighlightBlock.self,
    ]

    static func environment(
        _ mode: SyntaxMode = .strict, escaping: OutputEscaping = .none, undefined: UndefinedMode = .lenient,
        limits: LiquidLimits = .untimed, partials: [String: String] = [:]
    ) throws -> Environment {
        try Environment(
            limits: limits, syntax: mode, undefined: undefined, outputEscaping: escaping, tags: tags,
            partials: Rendering.Partials(partials))
    }

    static func render(
        _ source: String, _ globals: [String: LiquidValue] = [:], in environment: Environment? = nil,
        options: RenderOptions = RenderOptions()
    ) throws -> String {
        try (environment ?? self.environment()).parse(source, name: "test").render(globals, options: options)
    }
}
