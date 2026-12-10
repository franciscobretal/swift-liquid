/// A moment and the UTC offset it is shown at, with its calendar fields, for the `date` filter.
struct FilterDate {
    /// The furthest from 1970 a date may be, in seconds: about three million years either way, so calendar
    /// arithmetic never overflows.
    static let maxSeconds = 100_000_000_000_000
    /// The largest UTC offset a date is shown in, a week in seconds either way.
    static let maxUTCOffset = 86_400 * 7

    /// Seconds since 1970-01-01T00:00:00Z.
    let seconds: Int
    /// The fraction of the second, in nanoseconds.
    let nanoseconds: Int
    /// The offset from UTC the date is shown at, in seconds east of UTC.
    let utcOffset: Int

    let year: Int
    let month: Int
    let day: Int
    let hour: Int
    let minute: Int
    let second: Int
    /// 0 for Sunday through 6 for Saturday.
    let weekday: Int
    /// The day of the year, from 1.
    let dayOfYear: Int
    /// Days from 1970-01-01 to the local date.
    let localDays: Int

    /// The date `seconds` after the epoch, shown at `utcOffset`, or `nil` when either is out of range.
    init?(seconds: Int, nanoseconds: Int = 0, utcOffset: Int) {
        guard seconds.magnitude <= Self.maxSeconds, utcOffset.magnitude <= Self.maxUTCOffset else {
            return nil
        }
        self.seconds = seconds
        self.nanoseconds = nanoseconds
        self.utcOffset = utcOffset
        let local = seconds + utcOffset
        let days = IntegerMath.flooredDivision(local, 86_400) ?? 0
        let secondOfDay = local - days * 86_400
        (year, month, day) = CivilCalendar.civil(days: days)
        hour = secondOfDay / 3600
        minute = secondOfDay / 60 % 60
        second = secondOfDay % 60
        weekday = CivilCalendar.weekday(days: days)
        dayOfYear = days - CivilCalendar.days(year: year, month: 1, day: 1) + 1
        localDays = days
    }

    /// The moment a render stands for: `now` seconds since the epoch, shown at `utcOffset`.
    init?(now: Double, utcOffset: Int) {
        guard now.isFinite, now.magnitude <= Double(Self.maxSeconds) else {
            return nil
        }
        let whole = now.rounded(.down)
        let nanoseconds = Int(((now - whole) * 1_000_000_000).rounded(.down))
        self.init(seconds: Int(whole), nanoseconds: min(max(nanoseconds, 0), 999_999_999), utcOffset: utcOffset)
    }

    /// The ISO 8601 week-numbering year and week of this date.
    var isoWeek: (year: Int, week: Int) {
        let isoWeekday = weekday == 0 ? 7 : weekday
        let thursday = localDays + 4 - isoWeekday
        let thursdayYear = CivilCalendar.civil(days: thursday).year
        let firstDay = CivilCalendar.days(year: thursdayYear, month: 1, day: 1)
        return (thursdayYear, (thursday - firstDay) / 7 + 1)
    }
}
