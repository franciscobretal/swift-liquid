/// Whether `{{ }}` output is escaped.
///
/// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
public enum OutputEscaping: Sendable, Hashable {
    /// Output is written as is, exactly as Shopify Liquid writes it.
    case none
    /// Output is HTML-escaped unless the value is ``LiquidValue/safe(_:)``.
    case html
}
