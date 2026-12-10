import Liquid

/// liquid-spec's `IndexDrop`: an integer index reads Ruby's `%w[zero one two three four five][index]`, so `drop[0]`
/// is `zero`, `drop[-1]` is `five`, and an index out of range is `unknown`; a float index is `unknown` too, and any
/// other key is the key itself.
///
/// A ``LiquidDrop`` receives every key as a string, so `drop[1]` and `drop["1"]` both read `"1"` here, where Ruby
/// tells the integer from the string; no liquid-spec case reads a numeric string.
final class IndexDrop: LiquidDrop {
    private static let names = ["zero", "one", "two", "three", "four", "five"]

    func value(for key: String) -> LiquidValue? {
        if let index = Int(key) {
            return .string(Self.name(at: index) ?? "unknown")
        }
        guard Double(key) == nil || !key.contains(".") else {
            return "unknown"
        }
        return .string(key)
    }

    /// Ruby's array indexing: from the end for a negative index.
    private static func name(at index: Int) -> String? {
        let position = index < 0 ? names.count + index : index
        return names.indices.contains(position) ? names[position] : nil
    }
}
