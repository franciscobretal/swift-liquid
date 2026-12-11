extension LiquidValue {
    /// The `self` object this value is, if it is one.
    var selfDrop: SelfDrop? {
        guard case .drop(let drop) = self else {
            return nil
        }
        return drop.base as? SelfDrop
    }
}
