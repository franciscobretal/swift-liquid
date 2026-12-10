extension FilterNumber {
    /// The number of places `round` reads from its argument: truncated towards zero and clamped to
    /// ±``Rounding/maxPlaces``.
    var truncatedPlaces: Int {
        switch self {
        case .integer(let value):
            return min(max(value, -Rounding.maxPlaces), Rounding.maxPlaces)
        case .float(let value):
            guard !value.isNaN else {
                return 0
            }
            return Int(min(max(value, Double(-Rounding.maxPlaces)), Double(Rounding.maxPlaces)).rounded(.towardZero))
        }
    }
}
