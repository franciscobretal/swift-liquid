/// A variable and the keys read after it, as a template writes it: `article.title`, `settings.colors.primary`,
/// `product.images[0]` or `pages[handle].title`.
public struct VariableLookup: Sendable, Hashable {
    /// The steps of the lookup, the variable first.
    public let components: [PathComponent]

    /// Creates a lookup from its steps.
    ///
    /// - Parameter components: The variable first, then each key or index read from it.
    public init(_ components: [PathComponent]) {
        self.components = components
    }

    /// The name of the variable read first, or `nil` when the template computes it, as in `[name].title`.
    public var root: String? {
        guard case .key(let name)? = components.first else {
            return nil
        }
        return name
    }
}

extension VariableLookup: CustomStringConvertible {
    /// The lookup as a template could write it: `product.images[0].src`, with `["key"]` for a key that is not a
    /// word and `[…]` for a key computed when rendering.
    public var description: String {
        components.enumerated().map { position, component in
            switch component {
            case .key(let key) where Self.isWord(key): position == 0 ? key : ".\(key)"
            case .key(let key): "[\"\(key)\"]"
            case .index(let index): "[\(index)]"
            case .dynamic: "[…]"
            }
        }.joined()
    }

    private static func isWord(_ key: String) -> Bool {
        guard let first = key.utf8.first, ASCII.isIdentifierStart(first) else {
            return false
        }
        return key.utf8.allSatisfy { ASCII.isWord($0) || $0 == ASCII.dash }
    }
}
