/// The names of the inner scopes open at a point of the walk, the loop variables and partial arguments, counted so
/// that whether a name is in any of them is answered in constant time however many are open.
struct ScopeNames {
    private var open: [[String]] = []
    private var counts: [String: Int] = [:]

    func contains(_ name: String) -> Bool {
        counts[name] != nil
    }

    mutating func push(_ names: [String]) {
        open.append(names)
        for name in names {
            counts[name, default: 0] += 1
        }
    }

    /// Adds `name` to the innermost scope.
    mutating func add(_ name: String) {
        guard let last = open.indices.last else {
            return push([name])
        }
        open[last].append(name)
        counts[name, default: 0] += 1
    }

    mutating func pop() {
        guard let names = open.popLast() else {
            return
        }
        for name in names {
            let count = (counts[name] ?? 1) - 1
            counts[name] = count > 0 ? count : nil
        }
    }
}
