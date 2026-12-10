import Liquid

/// Data a template's host might pass by mistake or an attacker might control: extreme numbers, markup, huge and deeply
/// nested collections, and drops that answer every key or contain themselves.
public enum HostileData {
    /// The longest string the data holds, which a value seen while rendering may reach without being built by the
    /// template.
    public static let longestString = 50_000

    /// Every value the data picks from.
    static let pool: [LiquidValue] = scalars + texts + collections

    private static let scalars: [LiquidValue] = [
        .null, true, false, 0, -1, 7, .int(.max), .int(.min), 1.5, -0.0, .double(.nan), .double(.infinity),
        .double(-.infinity), 1e308, .double(.leastNonzeroMagnitude), .range(LiquidRange(.min, .max)),
        .range(LiquidRange(1, 1_000_000)), .range(LiquidRange(5, -5)),
    ]

    private static let texts: [LiquidValue] = [
        "", "<script>alert('x')</script>&amp;\"", "é", "a\u{301}", "\u{0}", "%Y-%m-%d %H:%M:%S %z %s", "2024-02-29",
        "1e400", " 12 ", "{{ x }}{% raw %}", "-9223372036854775809", "\u{FEFF}\u{202E}", .safe("safe &amp; sound"),
        .string(String(repeating: "ab<&", count: longestString / 4)),
    ]

    private static let collections: [LiquidValue] = [
        .array((0..<100_000).map { .int($0 % 97) }),
        .array(Array(repeating: "x<", count: 20_000)),
        [.null, 1, "a", [1, [2, [3]]], ["k": "v"], .double(.nan)],
        nested(depth: 200, object: false),
        nested(depth: 200, object: true),
        ["title": "<i>Title</i>", "price": 1999, "tags": ["a", "b", "a"], "empty": [], "none": .null],
        .object(LiquidObject((0..<5_000).map { ("k\($0)", .int($0)) })),
        .drop(AnyLiquidDrop(CyclicDrop(shape: 0))),
        .drop(AnyLiquidDrop(CyclicDrop(shape: 1))),
        .drop(AnyLiquidDrop(CyclicDrop(shape: 2))),
    ]

    private static func nested(depth: Int, object: Bool) -> LiquidValue {
        (0..<depth).reduce(LiquidValue.int(1)) { inner, _ in object ? ["a": inner] : [inner] }
    }

    /// The value for `key` in data chosen by `seed`, at `depth` drops below the globals.
    static func value(for key: String, seed: UInt64, depth: Int) -> LiquidValue {
        let hash = stableHash(key, seed &+ UInt64(depth))
        guard hash % 5 != 0 else {
            return .drop(AnyLiquidDrop(HostileDrop(seed: hash, depth: depth + 1)))
        }
        return pool[Int(hash % UInt64(pool.count))]
    }

    /// Globals for `source`: every word it contains, up to 64, bound to a hostile value, so whatever the template
    /// reads exists.
    public static func globals(for source: String, seed: UInt64) -> [String: LiquidValue] {
        var globals: [String: LiquidValue] = [:]
        for word in words(in: source).prefix(64) {
            globals[word] = value(for: word, seed: seed, depth: 0)
        }
        return globals
    }

    private static func words(in source: String) -> [String] {
        var words: [String] = []
        var seen: Set<Substring> = []
        var rest = Substring(source)
        while let start = rest.firstIndex(where: isWordStart) {
            let word = rest[start...].prefix { isWordStart($0) || $0.isNumber || $0 == "-" }
            rest = rest[word.endIndex...]
            if seen.insert(word).inserted {
                words.append(String(word))
            }
        }
        return words
    }

    private static func isWordStart(_ character: Character) -> Bool {
        character == "_" || (character.isASCII && character.isLetter)
    }

    /// FNV-1a of `text`'s UTF-8, mixed with `seed`: the same on every run and every platform.
    static func stableHash(_ text: String, _ seed: UInt64) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325 ^ seed
        for byte in text.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3
        }
        return hash ^ (hash >> 29)
    }
}
