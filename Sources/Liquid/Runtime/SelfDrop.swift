/// The `self` object: the variables of one scope, read by a name the template computes, as Shopify's `SelfDrop`.
///
/// It holds nothing. The renderer makes one per scope that reads `self`, the template's own and each partial's that
/// `render` isolates, and keeps it while that scope lasts, so `self` read twice in one scope is one instance, and
/// two `self` values are equal only when they read the same scope. A key read from it is a read of the variable of
/// that name in its scope, as the scope stands when the key is read; the renderer answers it, and the standard
/// filters that read a property (`map`, `where` and the like) answer it from the scopes as they are when the
/// filter is called. Anywhere else, as in a host's own filter, or once its scope has ended, it reads nothing.
///
/// It is written out as Ruby writes it, the name of Shopify's class, and it has no size and no elements.
final class SelfDrop: LiquidDrop {
    /// What `{{ self }}` writes: the name of Shopify's class, as Ruby's `to_s` writes a drop.
    static let text = "Liquid::SelfDrop"

    func value(for key: String) -> LiquidValue? {
        nil
    }
}
