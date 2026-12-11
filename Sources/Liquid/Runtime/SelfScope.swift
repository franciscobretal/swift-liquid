/// A scope that a `self` object reads, set aside while a partial that `render` entered renders in a scope of its
/// own: its variables and counters as they were when the partial started, which they stay until it ends.
struct SelfScope {
    /// The `self` object of the scope.
    let drop: SelfDrop
    /// The scope's variables, outermost first.
    let frames: [Frame]
    /// The scope's `increment` and `decrement` counters.
    let counters: [ByteKey: Int]

    /// What `name` reads in the scope, a variable and then a counter, and how many of its scopes were searched
    /// before the one that holds it. `nil` when neither holds it: the globals are next.
    func find(_ name: Name) -> (found: Reached?, searched: Int) {
        let (found, searched) = frames.variable(named: name)
        if found == nil, !counters.isEmpty, let counter = counters[ByteKey(text: name.text)] {
            return (.value(.int(counter)), searched)
        }
        return (found, searched)
    }
}
