extension LiquidValue {
    /// The deepest any walk over a value goes: writing, inspecting, comparing. A value nested deeper, such as a drop
    /// whose `toLiquid()` contains the drop itself, fails to write and compares unequal, instead of recursing without
    /// bound.
    package static let maxTraversalDepth = 64

    /// How many elements a walk visits when its caller gives no budget of its own. A render gives its remaining
    /// render score instead, so the walk is charged as it goes.
    package static let defaultTraversalBudget = 1 << 20
}
