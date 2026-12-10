/// What the template has certainly set at a point of the walk: the variables of its outermost scope and its
/// counters, and whether a `break` or `continue` has made the rest of the current branch unreachable.
struct AssignmentState {
    var assigned: Set<String> = []
    var counters: Set<String> = []
    var isReachable = true

    /// What both `self` and `other` certainly set.
    func meeting(_ other: AssignmentState) -> AssignmentState {
        AssignmentState(
            assigned: assigned.intersection(other.assigned), counters: counters.intersection(other.counters),
            isReachable: isReachable || other.isReachable)
    }
}
