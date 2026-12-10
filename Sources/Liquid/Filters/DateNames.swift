/// The month, weekday and zone names dates are written and read with.
enum DateNames {
    static let months = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
        "December",
    ]

    static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// The zone abbreviations read in date strings, with their offsets in hours. Abbreviations name fixed offsets;
    /// without a time zone database nothing else can be known about them.
    private static let zones: [String: Double] = [
        "z": 0, "ut": 0, "utc": 0, "gmt": 0,
        "est": -5, "edt": -4, "cst": -6, "cdt": -5, "mst": -7, "mdt": -6, "pst": -8, "pdt": -7,
        "akst": -9, "akdt": -8, "hst": -10,
        "wet": 0, "west": 1, "bst": 1, "cet": 1, "cest": 2, "eet": 2, "eest": 3, "msk": 3,
        "ist": 5.5, "jst": 9, "kst": 9, "awst": 8, "acst": 9.5, "aest": 10, "nzst": 12, "nzdt": 13,
    ]

    /// Every lowercased word that names a month (`march`, `mar`, `sept`), with its number from 1.
    private static let monthsByName: [String: Int] = {
        var names = ["sept": 9]
        for (index, month) in months.enumerated() {
            let lowered = month.lowercased()
            names[lowered] = index + 1
            names[String(lowered.prefix(3))] = index + 1
        }
        return names
    }()

    /// The month a lowercased word names (`march`, `mar`, `sept`), from 1, or `nil`.
    static func month(_ word: String) -> Int? {
        monthsByName[word]
    }

    /// The offset in seconds of a lowercased zone abbreviation, or `nil`.
    static func zoneOffset(_ word: String) -> Int? {
        zones[word].map { Int($0 * 3600) }
    }
}
