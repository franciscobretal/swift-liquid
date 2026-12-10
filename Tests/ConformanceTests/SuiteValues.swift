import Liquid

/// Reading the plain values a vendored suite file holds.
enum SuiteValues {
    /// The members of an object, or none when `value` is not one. A repeated key keeps its first value.
    static func dictionary(_ value: LiquidValue?) -> [String: LiquidValue] {
        guard case .object(let object) = value else {
            return [:]
        }
        return Dictionary(object.map { ($0.key, $0.value) }) { first, _ in first }
    }

    /// The strings in an array, or `nil` when `value` is not one.
    static func strings(_ value: LiquidValue?) -> [String]? {
        guard case .array(let elements) = value else {
            return nil
        }
        return elements.compactMap(string)
    }

    static func string(_ value: LiquidValue?) -> String? {
        guard case .string(let string) = value else {
            return nil
        }
        return string
    }
}
