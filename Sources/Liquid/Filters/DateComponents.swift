/// The fields a date string gave, before the missing ones are filled in from the render's `now`.
struct DateComponents {
    var year: Int?
    var month: Int?
    var day: Int?
    var hour: Int?
    var minute: Int?
    var second: Int?
    var nanoseconds: Int?
    /// The UTC offset the string named, in seconds east of UTC.
    var utcOffset: Int?

    /// Whether any date or time field was found.
    var isEmpty: Bool {
        year == nil && month == nil && day == nil && hour == nil && minute == nil && second == nil
    }

    /// The moment these fields name, or `nil` when a field is out of range. A missing year, month and day are
    /// taken from `now` down to the first one given, as Ruby's `Time.parse` does; `now` is called only then, so a
    /// date that names its year never depends on it. A time always comes with its hour, and missing minutes and
    /// seconds are zero.
    func date(now: () -> FilterDate?, displayOffset: Int) -> FilterDate? {
        guard displayOffset.magnitude <= FilterDate.maxUTCOffset else {
            return nil
        }
        var fields = self
        if year == nil {
            guard let now = now() else {
                return nil
            }
            fields.fillFromNow(now)
        }
        let month = fields.month ?? 1
        let day = fields.day ?? 1
        guard (1...12).contains(month), (1...31).contains(day), let year = fields.year, year.magnitude <= 1_000_000
        else {
            return nil
        }
        let hour = fields.hour ?? 0
        let minute = fields.minute ?? 0
        let second = fields.second ?? 0
        guard (0...24).contains(hour), (0...59).contains(minute), (0...60).contains(second) else {
            return nil
        }
        let days = CivilCalendar.days(year: year, month: month, day: day)
        let local = days * 86_400 + hour * 3600 + minute * 60 + second
        return FilterDate(
            seconds: local - displayOffset, nanoseconds: fields.nanoseconds ?? 0, utcOffset: displayOffset)
    }

    /// Fills the year, and the month and day while they are missing. Nothing below the day can be missing here:
    /// fields that are not empty and have no day have an hour.
    private mutating func fillFromNow(_ now: FilterDate) {
        year = now.year
        guard month == nil else {
            return
        }
        month = now.month
        day = day ?? now.day
    }
}
