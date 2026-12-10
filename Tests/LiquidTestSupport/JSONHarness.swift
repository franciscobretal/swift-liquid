import Liquid

/// Reads JSON for tests, turning the outcome into a value to compare.
public enum JSONHarness {
    /// The value `json` holds, or `nil` when reading it fails.
    public static func value(_ json: String, maxDepth: Int = LiquidValue.defaultMaxDecodingDepth) -> LiquidValue? {
        try? LiquidValue(json: json, maxDepth: maxDepth)
    }

    /// The error reading `bytes` throws, or `nil` when it reads.
    public static func error(
        _ bytes: [UInt8], maxDepth: Int = LiquidValue.defaultMaxDecodingDepth
    ) -> LiquidJSONError? {
        do {
            _ = try LiquidValue(json: bytes, maxDepth: maxDepth)
            return nil
        } catch let error as LiquidJSONError {
            return error
        } catch {
            return LiquidJSONError(kind: .syntax, message: "unexpected \(error)", offset: -1, line: 0, column: 0)
        }
    }

    /// The error reading `json` throws, or `nil` when it reads.
    public static func error(_ json: String, maxDepth: Int = LiquidValue.defaultMaxDecodingDepth) -> LiquidJSONError? {
        error(Array(json.utf8), maxDepth: maxDepth)
    }
}
