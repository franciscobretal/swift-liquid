import Liquid

/// liquid-spec's `IndexDrop`: `drop[0]` to `drop[5]` are the numbers' English names, a larger index is `unknown`,
/// and any other key is the key itself.
///
/// A ``LiquidDrop`` receives every key as a string, so `drop[0]` and `drop["0"]` both read `"0"` here, where Ruby
/// tells the integer from the string; no liquid-spec case reads a numeric string.
final class IndexDrop: LiquidDrop {
    private static let names = ["zero", "one", "two", "three", "four", "five"]

    func value(for key: String) -> LiquidValue? {
        guard !key.isEmpty, key.utf8.allSatisfy({ (0x30...0x39).contains($0) }) else {
            return .string(key)
        }
        guard let index = Int(key), Self.names.indices.contains(index) else {
            return "unknown"
        }
        return .string(Self.names[index])
    }
}
