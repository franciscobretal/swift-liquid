/// Decimal numbers that Swift 6.4's `Double(_: String)`, and the `strtod` of Apple systems that share its
/// arbitrary-precision division, fail an assertion on. No test may give one to either: the expected values here were
/// computed apart, by exact arithmetic.
public enum TrappingDecimals {
    /// The number a fuzzer found in a JSON document: 150 digits, a point and 14 more.
    public static let long =
        "922338888888888888888888888888888823369543369089222222222222222222222369022888888888823369543369089"
        + "222222222222222222222369022222222222222222222222250.22222222222222"
    /// The nearest `Double` to ``long``, 9.223388888888888e+149.
    public static let longValue = Double(bitPattern: 0x5F12_087F_6C21_5541)

    /// A number short enough for a filter to read from a string: 44 digits, a point and 14 more, 59 bytes.
    public static let short = "91927340558240285007004110733404101097619521.58290435269632"
    /// The nearest `Double` to ``short``, 9.192734055824028e+43.
    public static let shortValue = Double(bitPattern: 0x4910_7D18_B1F3_996A)

    /// Whether the standard library may trap on a number of `count` significant digits: the counts whose space for
    /// the division it sizes one word short (29, 58, 106, 164 and so on).
    public static func mayTrap(significantDigits count: Int) -> Bool {
        ((count * 1701) >> 9) % 32 == 0
    }
}
