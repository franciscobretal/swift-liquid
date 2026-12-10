import Liquid

/// liquid-spec's `MethodDrop`: a property named `echo_N`, `square_N` or `double_N` is N, N² or 2N, as a string.
final class MethodDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? {
        guard let separator = key.firstIndex(of: "_"), let number = Self.digits(key[key.index(after: separator)...])
        else {
            return nil
        }
        let result: (Int, Bool)? =
            switch key[..<separator] {
            case "echo": (number, false)
            case "square": number.multipliedReportingOverflow(by: number)
            case "double": number.multipliedReportingOverflow(by: 2)
            default: nil
            }
        guard let (value, overflow) = result, !overflow else {
            return nil
        }
        return .string(String(value))
    }

    /// The number `text` writes, when it is only ASCII digits, as Ruby's `\d+` reads it.
    private static func digits(_ text: Substring) -> Int? {
        guard !text.isEmpty, text.utf8.allSatisfy({ (0x30...0x39).contains($0) }) else {
            return nil
        }
        return Int(text)
    }
}
