/// A value that a template reads, compares, filters and renders.
///
/// Build values with Swift literals, or decode them from JSON:
///
/// ```swift
/// let page: LiquidValue = ["title": "Installation", "tags": ["setup", "swift"], "word_count": 640]
/// ```
///
/// Values are immutable and `Sendable`, so one set of globals can be shared by any number of concurrent renders.
/// `==` compares cases and payloads exactly, strings by their UTF-8 bytes as Ruby does; a template's `==`, which
/// also treats `1` and `1.0` as equal, follows Liquid's rules instead.
///
/// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
public enum LiquidValue: Sendable, Hashable {
    /// The absence of a value: Liquid's `nil`.
    case null
    /// A boolean.
    case bool(Bool)
    /// A whole number. Arithmetic on it is checked: overflow is a render error, never a trap.
    case int(Int)
    /// A floating-point number.
    case double(Double)
    /// Text, escaped on output when the environment escapes HTML.
    case string(String)
    /// HTML that is already safe to emit and is never escaped again.
    case safe(String)
    /// An ordered list of values.
    case array([LiquidValue])
    /// An insertion-ordered map from strings to values.
    case object(LiquidObject)
    /// An inclusive range of integers, iterated lazily and never materialised.
    case range(LiquidRange)
    /// A host object resolved key by key.
    case drop(AnyLiquidDrop)
}
