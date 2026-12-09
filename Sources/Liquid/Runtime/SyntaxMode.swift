/// How strictly templates are parsed.
///
/// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
public enum SyntaxMode: Sendable, Hashable {
    /// Malformed markup is recovered the way Shopify's lax parser recovers it, silently.
    case lax
    /// Malformed markup is recovered as in ``lax``, and each recovery is recorded in ``Template/warnings``.
    case warn
    /// Malformed markup, and any filter the environment does not define, is an error.
    case strict
}
