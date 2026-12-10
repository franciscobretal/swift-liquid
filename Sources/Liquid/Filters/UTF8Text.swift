/// Checks and repairs UTF-8 that came from decoding, without allocating more than a filter's limit.
enum UTF8Text {
    /// Whether `bytes` are valid UTF-8.
    static func isValid(_ bytes: [UInt8]) -> Bool {
        var iterator = bytes.makeIterator()
        var codec = UTF8()
        while true {
            switch codec.decode(&iterator) {
            case .scalarValue: continue
            case .emptyInput: return true
            case .error: return false
            }
        }
    }

    /// The UTF-8 size of `bytes` once each invalid sequence is replaced by U+FFFD.
    static func repairedCount(_ bytes: [UInt8]) -> Int {
        var iterator = bytes.makeIterator()
        var codec = UTF8()
        var count = 0
        while true {
            switch codec.decode(&iterator) {
            case .scalarValue(let scalar): count += UTF8.width(scalar)
            case .emptyInput: return count
            case .error: count += 3
            }
        }
    }

    /// `bytes` as text, each invalid sequence replaced by U+FFFD, after checking the result against the limit.
    static func repaired(_ bytes: [UInt8], _ run: FilterRun) throws -> String {
        try run.check(bytes: repairedCount(bytes))
        return String(decoding: bytes, as: UTF8.self)
    }
}
