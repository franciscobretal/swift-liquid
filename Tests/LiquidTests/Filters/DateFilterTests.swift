import Liquid
import LiquidTestSupport
import Testing

@Suite("date")
struct DateFilterTests {
    /// 2023-11-14T22:13:20.5Z, a Tuesday.
    private let context = FilterContext(now: 1_700_000_000.5)

    private func format(_ input: LiquidValue, _ format: String, utcOffset: Int = 0) throws -> LiquidValue {
        try apply("date", input, [.string(format)], context: FilterContext(now: 1_700_000_000.5, utcOffset: utcOffset))
    }

    @Test func timestamps() throws {
        #expect(try format(1_152_098_955, "%m/%d/%Y") == "07/05/2006")
        #expect(try format("1152098955", "%c") == "Wed Jul  5 11:29:15 2006")
        #expect(try format(-1, "%F %T") == "1969-12-31 23:59:59")
        #expect(try format(0, "%F %T %z", utcOffset: 3600) == "1970-01-01 01:00:00 +0100")
        #expect(try format(0, "%F %T %:z", utcOffset: -34_200) == "1969-12-31 14:30:00 -09:30")
        #expect(try format("-1152098955", "%Y") == "-1152098955")
    }

    @Test func nowAndTodayReadTheContext() throws {
        #expect(try format("now", "%s %L %F %T %A") == "1700000000 500 2023-11-14 22:13:20 Tuesday")
        #expect(try format("Today", "%F") == "2023-11-14")
        #expect(try format("now", "%F %H", utcOffset: 7200) == "2023-11-15 00")
        let never = FilterContext(now: .nan)
        #expect(try apply("date", "now", ["%Y"], context: never) == "now")
        #expect(try apply("date", "10:00", ["%Y"], context: never) == "10:00")
        for now in [Double.nan, .infinity, -.infinity, 1e300] {
            let broken = FilterContext(now: now)
            #expect(try apply("date", "2016-03-14 10:15", ["%F %R"], context: broken) == "2016-03-14 10:15")
            #expect(try apply("date", "March 3 2016", ["%F"], context: broken) == "2016-03-03")
            #expect(try apply("date", "March 3", ["%F"], context: broken) == "March 3")
        }
    }

    @Test func isoAndCommonStrings() throws {
        #expect(try format("2016-03-14", "%F %T") == "2016-03-14 00:00:00")
        #expect(try format("2016-03-14T10:15:30Z", "%F %T %Z") == "2016-03-14 10:15:30 UTC")
        #expect(try format("2016-03-14T10:15:30+05:30", "%H:%M %z %s") == "10:15 +0530 1457930730")
        #expect(try format("2016-03-14 10:15 -0800", "%H %::z") == "10 -08:00:00")
        #expect(try format("2016-03-14 10:15 -08", "%H %z") == "10 -0800")
        #expect(
            try format("2024-01-01 00:00:00.005 +00:00", "%N %3N %L %6L %12N")
                == "005000000 005 005 005000 005000000000")
        #expect(try format("March 14, 2016", "%b %d, %y") == "Mar 14, 16")
        #expect(try format("14 March 2016", "%F") == "2016-03-14")
        #expect(try format("Mon, 14 Mar 2016 10:00:00 +0000", "%F %T") == "2016-03-14 10:00:00")
        #expect(try format("Mon Mar 14 10:00:00 EST 2016", "%H %z") == "10 -0500")
        #expect(try format("Sept 3rd 16", "%F") == "2016-09-03")
        #expect(try format("Mar 14 69", "%Y") == "1969")
        #expect(try format("2016/03/14", "%F") == "2016-03-14")
        #expect(try format("03/14/2016", "%F") == "2016-03-14")
        #expect(try format("2016-02-30", "%F") == "2016-03-01")
        #expect(try format("2016-03-14 10:00 UTC+2", "%H %z") == "10 +0200")
        #expect(try format("2016-03-14 10:00 IST", "%z") == "+0530")
    }

    @Test func missingFieldsComeFromNow() throws {
        #expect(try format("10:30", "%F %T") == "2023-11-14 10:30:00")
        #expect(try format("3pm", "%F %H:%M") == "2023-11-14 15:00")
        #expect(try format("12am", "%H") == "00")
        #expect(try format("12:30 pm", "%H:%M") == "12:30")
        #expect(try format("0:30 am", "%H:%M") == "00:30")
        #expect(try format("0 pm", "%H") == "12")
        #expect(try format("13 pm", "%H") == "13")
        #expect(try format("2016-03-14 3 p.m.", "%H") == "15")
        #expect(try format("3 A.M.", "%H") == "03")
        #expect(try format("10:15 P.M.", "%H:%M") == "22:15")
        #expect(try format("3 p.m", "%H") == "3 p.m")
        #expect(try format("2016-03-14 13:05 am", "%F %R") == "2016-03-14 01:05")
        #expect(try format("March 14", "%F") == "2023-03-14")
        #expect(try format("3/14", "%F") == "2023-03-14")
        #expect(try format("March 2016", "%F") == "2016-03-01")
        #expect(try format("10:30", "%F", utcOffset: 7200) == "2023-11-15")
        #expect(try format("10:30 +09:00", "%F %z") == "2023-11-15 +0900")
    }

    @Test func whatIsNotADateIsReturnedUnchanged() throws {
        for input: LiquidValue in [
            "hello", "", "2016-13-01", "2016-03-32", "25:00", "10:61", "March March 1", "1 2 3", "14 2016",
            "99999999999999999999", "16/03/14", "2016-03", "March 1 2 3", "March 12345", 1.5, true, .null, ["a"],
            .int(Int.max),
        ] {
            #expect(try format(input, "%Y") == input)
        }
        #expect(try apply("date", "2016-03-14", [""]) == "2016-03-14")
        #expect(try apply("date", "2016-03-14", [.null]) == "2016-03-14")
        #expect(try format(0, "%Y", utcOffset: 86_400 * 8) == 0)
    }

    @Test func dateDirectives() throws {
        let date: LiquidValue = "2024-01-01 09:05:03 +00:00"
        #expect(try format(date, "%Y %C %y %m %B %b %h %d %e %j") == "2024 20 24 01 January Jan Jan 01  1 001")
        #expect(try format(date, "%A %a %u %w %U %W %V %G %g") == "Monday Mon 1 1 00 01 01 2024 24")
        #expect(try format(date, "%H %k %I %l %M %S %p %P %s") == "09  9 09  9 05 03 AM am 1704099903")
        #expect(
            try format(date, "%D|%x|%F|%T|%X|%R|%r")
                == "01/01/24|01/01/24|2024-01-01|09:05:03|09:05:03|09:05|09:05:03 AM")
        #expect(try format(date, "%v|%+") == " 1-JAN-2024|Mon Jan  1 09:05:03 UTC 2024")
        #expect(try format(date, "%n%t%%") == "\n\t%")
        #expect(try format("2024-12-31 23:00", "%j %U %W %I %p") == "366 52 53 11 PM")
        #expect(try format("2024-12-30 12:00", "%V %G %g") == "01 2025 25")
        #expect(try format("2021-01-01 12:00", "%V %G %g") == "53 2020 20")
        #expect(try format("2024-03-14 12:00", "%Z", utcOffset: 3600) == "")
        #expect(try format(.int(-62_167_219_200 - 86_400 * 365), "%F %y") == "-0001-01-01 99")
    }

    @Test func flagsAndWidths() throws {
        let date: LiquidValue = "2024-01-01 09:00:00 +00:00"
        #expect(try format(date, "%-d %-m %-H %-M %-S %-j") == "1 1 9 0 0 1")
        #expect(try format(date, "%_m %_H %05d %0e %3d") == " 1  9 00001 01 001")
        #expect(try format(date, "%^a %^B %#b %#p %^p %#Z") == "MON JANUARY JAN am AM utc")
        #expect(try format(date, "%10A|%-10A|%010a") == "    Monday|Monday|0000000Mon")
        #expect(try format(date, "%^c") == "MON JAN  1 09:00:00 2024")
        #expect(try format(date, "%20F") == "          2024-01-01")
        #expect(try format(date, "%Ey %Od") == "24 01")
        #expect(try format(date, "%Q %5Q %") == "%Q %5Q %")
        #expect(try format(date, "100%") == "100%")
    }

    @Test func argumentsAndLimits() {
        #expect(failure("date", "now", [])?.message == "wrong number of arguments (given 1, expected 2)")
        #expect(failure("date", "now", ["%Y", "x"])?.kind == .argument)
        let small = FilterContext(limits: LiquidLimits(maxAssignBytes: 10, maxRenderDuration: nil))
        #expect(failure("date", 0, ["%100Y"], context: small)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("date", 0, ["%100A"], context: small)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("date", 0, ["%100N"], context: small)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("date", 0, ["%Y%Y%Y"], context: small)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("date", 0, ["%99999999999999999999999Y"])?.kind == .limitExceeded(.assignBytes))
        #expect(failure("date", 0, ["%9223372036854775809Y"])?.kind == .limitExceeded(.assignBytes))
        #expect(failure("date", 0, ["%Y%Y"], context: small) == nil)
    }

    @Test func extremeIntegersAreNotDates() throws {
        #expect(try apply("date", .int(Int.min), ["%Y"]) == .int(Int.min))
        #expect(try apply("date", .int(Int.max), ["%Y"]) == .int(Int.max))
        for offset in [Int.min, Int.max, Int.min + 1] {
            let context = FilterContext(now: 0, utcOffset: offset)
            #expect(try apply("date", 0, ["%z"], context: context) == 0)
            #expect(try apply("date", "now", ["%z"], context: context) == "now")
            #expect(try apply("date", "2016-03-14", ["%F"], context: context) == "2016-03-14")
        }
        #expect(try apply("abs", .int(Int.min + 1), []) == .int(Int.max))
        #expect(failure("abs", .int(Int.min), [])?.message == "integer overflow")
    }
}
