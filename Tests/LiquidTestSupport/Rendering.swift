import Liquid
import Testing

/// Renders templates for the tests, with Shopify's behaviour by default: lax parsing and no escaping.
public enum Rendering {
    /// Partials kept as source, by name.
    public struct Partials: PartialSource {
        /// The sources, by name.
        public let sources: [String: String]

        /// Creates a source of partials.
        public init(_ sources: [String: String]) {
            self.sources = sources
        }

        /// The partial's source, or `nil`.
        public func partial(named name: String) throws -> PartialContent? {
            sources[name].map(PartialContent.source)
        }
    }

    /// An environment for rendering tests.
    public static func environment(
        _ mode: SyntaxMode = .lax, escaping: OutputEscaping = .none, undefined: UndefinedMode = .lenient,
        limits: LiquidLimits = .default, filters: [Filter] = [], partials: [String: String] = [:],
        allowsInclude: Bool = true
    ) -> Environment {
        Environment(
            limits: limits, syntax: mode, undefined: undefined, outputEscaping: escaping,
            filters: TestEnvironments.filters + filters, partials: Partials(partials), allowsInclude: allowsInclude)
    }

    /// The output of `source` rendered with `globals` in `environment`.
    public static func render(
        _ source: String, _ globals: [String: LiquidValue] = [:], in environment: Environment = environment(),
        options: RenderOptions = RenderOptions(now: 0)
    ) throws -> String {
        try environment.parse(source, name: "test").render(globals, options: options)
    }

    /// The error rendering `source` throws, recording an issue when it throws something else or nothing.
    public static func error(
        _ source: String, _ globals: [String: LiquidValue] = [:], in environment: Environment = environment(),
        options: RenderOptions = RenderOptions(now: 0), sourceLocation: SourceLocation = #_sourceLocation
    ) -> LiquidError? {
        thrownLiquidError(sourceLocation: sourceLocation) {
            try render(source, globals, in: environment, options: options)
        }
    }
}

/// The `LiquidError` that `body` throws, recording a test issue when it throws something else or nothing.
///
/// From Swift 6.1, `#expect(throws:)` returns the error it caught; Swift 6.0, the oldest toolchain the package
/// supports, returns nothing, so tests that inspect an error read it through this function.
public func thrownLiquidError<Result>(
    sourceLocation: SourceLocation = #_sourceLocation, _ body: () throws -> Result
) -> LiquidError? {
    do {
        _ = try body()
    } catch let error as LiquidError {
        return error
    } catch {
        Issue.record("Expected a LiquidError, but \(error) was thrown", sourceLocation: sourceLocation)
        return nil
    }
    Issue.record("Expected a LiquidError, but nothing was thrown", sourceLocation: sourceLocation)
    return nil
}
