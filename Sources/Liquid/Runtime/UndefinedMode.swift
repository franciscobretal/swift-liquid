/// What a render does when a template reads a variable that does not exist.
///
/// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
public enum UndefinedMode: Sendable, Hashable {
    /// The variable is `nil` and renders nothing, as in Shopify Liquid.
    case lenient
    /// Reading the variable throws ``LiquidError/Kind/undefinedVariable``.
    case strict
}
