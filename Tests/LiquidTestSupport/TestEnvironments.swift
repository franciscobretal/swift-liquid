import Liquid

/// Environments and helpers the test targets share.
public enum TestEnvironments {
    /// Filters the tests use, standing in for the standard set until it exists.
    public static let filters: [Filter] = [
        "upcase", "downcase", "append", "default", "truncate", "date", "size", "join", "escape", "plus",
    ]
    .map { name in Filter(name: name) { input, _ in input } }

    /// An environment in `mode` with the test filters.
    public static func environment(_ mode: SyntaxMode = .strict, limits: LiquidLimits = .default) -> Environment {
        Environment(limits: limits, syntax: mode, filters: filters)
    }

    /// Parses `source` in `mode` and dumps its tree.
    public static func dump(_ source: String, _ mode: SyntaxMode = .strict) throws -> String {
        ASTDump.template(try environment(mode).parse(source))
    }

    /// The error parsing `source` in `mode` throws, or `nil` when it parses.
    public static func parseError(_ source: String, _ mode: SyntaxMode = .strict, limits: LiquidLimits = .default)
        -> LiquidError?
    {
        do {
            _ = try environment(mode, limits: limits).parse(source, name: "test")
            return nil
        } catch let error as LiquidError {
            return error
        } catch {
            return LiquidError(kind: .render, message: "unexpected \(error)", location: nil)
        }
    }
}
