/// The filters that encode text as Base64 and decode it, in the standard and the URL-safe alphabets, with padding,
/// as Ruby's `strict_encode64` and `urlsafe_encode64`.
///
/// Decoded bytes that are not valid UTF-8 are repaired with U+FFFD, since a Liquid value is text.
enum Base64Filters {
    static let all: [Filter] = [encode, decode, urlSafeEncode, urlSafeDecode]

    /// The bytes of Base64 a point of decoding pays for, beyond reading them: decoding and repairing the result
    /// costs a few times what reading text does.
    private static let decodedBytesPerPoint = 8

    static let encode = FilterBuilder.make("base64_encode") { input, run in
        .string(try encoded(run.text(input), alphabet: Base64.standard, run))
    }

    static let decode = FilterBuilder.make("base64_decode") { input, run in
        let text = try run.text(input)
        try run.chargeWork(bytes: text.utf8.count, bytesPerPoint: Self.decodedBytesPerPoint)
        try run.check(bytes: text.utf8.count / 4 * 3)
        guard let bytes = Base64.decode(text.utf8, urlSafe: false) else {
            throw FilterError.argument("invalid base64 provided to base64_decode")
        }
        return .string(try UTF8Text.repaired(bytes, run))
    }

    static let urlSafeEncode = FilterBuilder.make("base64_url_safe_encode") { input, run in
        .string(try encoded(run.text(input), alphabet: Base64.urlSafe, run))
    }

    static let urlSafeDecode = FilterBuilder.make("base64_url_safe_decode") { input, run in
        let text = try run.text(input)
        try run.chargeWork(bytes: text.utf8.count, bytesPerPoint: Self.decodedBytesPerPoint)
        try run.check(bytes: text.utf8.count / 4 * 3 + 3)
        guard let bytes = Base64.decode(Base64.padded(text).utf8, urlSafe: true) else {
            throw FilterError.argument("invalid base64 provided to base64_url_safe_decode")
        }
        return .string(try UTF8Text.repaired(bytes, run))
    }

    private static func encoded(_ text: String, alphabet: [UInt8], _ run: FilterRun) throws -> String {
        let count = text.utf8.count
        let groups = min(count / 3 + (count % 3 == 0 ? 0 : 1), Int.max / 4) * 4
        try run.check(bytes: groups)
        return TextScanning.text(Base64.encode(Array(text.utf8), alphabet: alphabet))
    }
}
