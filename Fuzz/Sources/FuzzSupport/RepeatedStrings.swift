/// The strings a JSON document writes more than once, found in one pass: any string, when the document escapes a
/// character, since an escape can spell one string two ways.
public struct RepeatedStrings: Sendable {
    /// No string repeated.
    public static let none = RepeatedStrings(all: false, repeated: [])

    private let all: Bool
    private let repeated: Set<String>

    private init(all: Bool, repeated: Set<String>) {
        self.all = all
        self.repeated = repeated
    }

    /// The strings `document` writes more than once.
    public init(_ document: [UInt8]) {
        guard !document.contains(UInt8(ascii: "\\")) else {
            self.init(all: true, repeated: [])
            return
        }
        var seen = Set<String>()
        var repeated = Set<String>()
        let pieces = document.split(separator: UInt8(ascii: "\""), omittingEmptySubsequences: false)
        for (index, piece) in pieces.enumerated() where index % 2 == 1 {
            let text = String(decoding: piece, as: UTF8.self)
            if !seen.insert(text).inserted {
                repeated.insert(text)
            }
        }
        self.init(all: false, repeated: repeated)
    }

    /// Whether `string` may be written more than once.
    public func contains(_ string: String) -> Bool {
        all || repeated.contains(string)
    }
}
