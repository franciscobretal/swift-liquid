/// A cursor over a fuzzer's input: a few leading bytes choose the configuration, the rest is the document.
///
/// Reading past the end gives zeros, so every input, however short, is a valid configuration.
public struct FuzzInput {
    private let bytes: [UInt8]
    private var position = 0

    /// A cursor at the start of `bytes`.
    public init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    /// Whether every byte has been read.
    public var isAtEnd: Bool {
        position >= bytes.count
    }

    /// The next byte, or zero past the end.
    public mutating func byte() -> UInt8 {
        guard position < bytes.count else {
            return 0
        }
        defer { position += 1 }
        return bytes[position]
    }

    /// The next two bytes as a number.
    public mutating func word() -> Int {
        Int(byte()) << 8 | Int(byte())
    }

    /// One of `options`, chosen by the next byte.
    public mutating func pick<Option>(_ options: [Option]) -> Option {
        options[Int(byte()) % options.count]
    }

    /// Whether the next byte is odd.
    public mutating func flag() -> Bool {
        byte() & 1 == 1
    }

    /// Up to `count` of the next bytes.
    public mutating func take(_ count: Int) -> [UInt8] {
        let end = min(bytes.count, position + max(0, count))
        defer { position = end }
        return Array(bytes[min(position, end)..<end])
    }

    /// Every byte not read yet.
    public mutating func rest() -> [UInt8] {
        take(bytes.count - position)
    }

    /// Every byte not read yet, as text; invalid UTF-8 becomes replacement characters.
    public mutating func restText() -> String {
        String(decoding: rest(), as: UTF8.self)
    }
}
