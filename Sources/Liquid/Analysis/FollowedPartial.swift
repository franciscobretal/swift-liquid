/// A partial analysis is inside, and what to restore when it leaves it.
enum FollowedPartial {
    /// A `render` partial, which replaced the scopes and counters with its own.
    case render(scopes: [Set<String>], counters: Set<String>)
    /// An `include` partial, which pushed a scope for its arguments.
    case include
}
