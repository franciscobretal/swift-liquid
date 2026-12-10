import Liquid

/// Environments and helpers the test targets share.
public enum TestEnvironments {
    /// An environment in `mode`, with the standard filters.
    public static func environment(_ mode: SyntaxMode = .strict, limits: LiquidLimits = .untimed) -> Environment {
        Environment(limits: limits, syntax: mode)
    }

    /// Parses `source` in `mode` and dumps its tree.
    public static func dump(_ source: String, _ mode: SyntaxMode = .strict) throws -> String {
        ASTDump.template(try environment(mode).parse(source))
    }

    /// The error parsing `source` in `mode` throws, or `nil` when it parses.
    public static func parseError(_ source: String, _ mode: SyntaxMode = .strict, limits: LiquidLimits = .untimed)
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
