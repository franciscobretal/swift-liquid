import Liquid
import LiquidTestSupport
import Testing

@Suite("Truncate filters")
struct TruncateFilterTests {
    private let text: LiquidValue = "Ground control to Major Tom."

    @Test func truncate() throws {
        #expect(try apply("truncate", text, [20]) == "Ground control to...")
        #expect(try apply("truncate", text, [25, ", and so on"]) == "Ground control, and so on")
        #expect(try apply("truncate", text, [20, ""]) == "Ground control to Ma")
        #expect(try apply("truncate", text, [20, .null]) == "Ground control to Ma")
        #expect(try apply("truncate", "short", [20]) == "short")
        #expect(try apply("truncate", "short", [5]) == "short")
        #expect(try apply("truncate", "abcdef", [2]) == "...")
        #expect(try apply("truncate", "abcdef", [-1]) == "...")
        #expect(try apply("truncate", "abcdef", ["3"]) == "...")
        #expect(try apply("truncate", .null, [5]) == .null)
        #expect(
            try apply("truncate", .string(String(repeating: "a", count: 60)), [])
                == .string(
                    String(repeating: "a", count: 47) + "..."))
        #expect(try apply("truncate", "日本語テキスト", [5, "…"]) == "日本語テ…")
        #expect(try apply("truncate", "abcdef", [.int(Int.max)]) == "abcdef")
        #expect(try apply("truncate", "abcdef", [.int(Int.min)]) == "...")
    }

    @Test func truncateRejectsANonIntegerLength() {
        #expect(failure("truncate", text, [.null])?.message == "invalid integer")
        #expect(failure("truncate", text, [2.5])?.kind == .argument)
        #expect(failure("truncate", text, ["ten"])?.kind == .argument)
        #expect(failure("truncate", text, [1, "a", "b"])?.kind == .argument)
    }

    @Test func integerArgumentsAreReadAsRubyReadsThem() throws {
        #expect(try apply("truncate", "abcdefghijklmnopqrstuvwxyz", [" 0x10 ", ""]) == "abcdefghijklmnop")
        #expect(try apply("truncate", "abcdefghijklmnopqrstuvwxyz", ["0b101", ""]) == "abcde")
        #expect(try apply("truncate", "abcdefghijklmnopqrstuvwxyz", ["0o7", ""]) == "abcdefg")
        #expect(try apply("truncate", "abcdefghijklmnopqrstuvwxyz", ["010", ""]) == "abcdefgh")
        #expect(try apply("truncate", "abcdefghijklmnopqrstuvwxyz", ["1_0", ""]) == "abcdefghij")
        #expect(try apply("truncate", "abcdefghijklmnopqrstuvwxyz", ["+3", ""]) == "abc")
        #expect(try apply("truncate", "abcdef", ["99999999999999999999999", ""]) == "abcdef")
        #expect(try apply("truncate", "abcdef", ["-99999999999999999999999", ""]) == "")
        for invalid: LiquidValue in ["08", "1__0", "_1", "1_", "0x", "", "--1", true, ["1"]] {
            #expect(failure("truncate", "abc", [invalid])?.message == "invalid integer")
        }
    }

    @Test func truncatewords() throws {
        #expect(try apply("truncatewords", text, [3]) == "Ground control to...")
        #expect(try apply("truncatewords", text, [3, "--"]) == "Ground control to--")
        #expect(try apply("truncatewords", "one  two\tthree\nfour", [3]) == "one two three...")
        #expect(try apply("truncatewords", "one two three four", [0]) == "one...")
        #expect(try apply("truncatewords", "one two three four", [-5]) == "one...")
        #expect(try apply("truncatewords", "  one   two ", [5]) == "  one   two ")
        #expect(try apply("truncatewords", "one two", [2]) == "one two")
        #expect(try apply("truncatewords", "one two three", [2, 1]) == "one two1")
        #expect(try apply("truncatewords", "one two three", [.int(Int.max)]) == "one two three")
        #expect(try apply("truncatewords", .null, [2]) == .null)
        let many: LiquidValue = .string((1...20).map(String.init).joined(separator: " "))
        #expect(try apply("truncatewords", many, []) == "1 2 3 4 5 6 7 8 9 10 11 12 13 14 15...")
        #expect(failure("truncatewords", text, [.null])?.kind == .argument)
    }

    @Test func slicesText() throws {
        #expect(try apply("slice", "hello", [1]) == "e")
        #expect(try apply("slice", "hello", [1, 3]) == "ell")
        #expect(try apply("slice", "hello", ["3", "2"]) == "lo")
        #expect(try apply("slice", "Liquid", [-2]) == "i")
        #expect(try apply("slice", "Liquid", [-2, 99]) == "id")
        #expect(try apply("slice", "Liquid", [-2, -1]) == "")
        #expect(try apply("slice", "Liquid", [-7]) == "")
        #expect(try apply("slice", "hello", [5]) == "")
        #expect(try apply("slice", "hello", [99]) == "")
        #expect(try apply("slice", "hello", [1, .null]) == "e")
        #expect(try apply("slice", 12345, [1, 2]) == "23")
        #expect(try apply("slice", "日本語", [1]) == "本")
        #expect(try apply("slice", "hello", [.int(Int.min), .int(Int.max)]) == "")
        #expect(try apply("slice", "hello", [2, .int(Int.max)]) == "llo")
    }

    @Test func slicesArrays() throws {
        let numbers: LiquidValue = [1, 2, 3, 4, 5]
        #expect(try apply("slice", numbers, [2, 3]) == [3, 4, 5])
        #expect(try apply("slice", numbers, [-1]) == [5])
        #expect(try apply("slice", numbers, [9]) == [])
        #expect(try apply("slice", numbers, [0, -1]) == [])
        #expect(try apply("slice", .range(LiquidRange(1, 5)), [1, 2]) == "..")
    }

    @Test func sliceRejectsBadArguments() {
        #expect(failure("slice", "hello", [])?.message == "wrong number of arguments (given 1, expected 2..3)")
        #expect(failure("slice", "hello", [2.2])?.message == "invalid integer")
        #expect(failure("slice", "hello", [1, "x"])?.message == "invalid integer")
        #expect(failure("slice", "hello", [.null, 1])?.message == "invalid integer")
    }

    @Test func truncationIsBoundedByTheLimit() {
        let context = FilterHarness.limited(10)
        let long: LiquidValue = .string(String(repeating: "a", count: 20))
        #expect(failure("truncate", long, [12, ""], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("truncate", long, [10, ""], context: context) == nil)
        #expect(
            failure("truncatewords", "a b c d e f g", [5, "..."], context: context)?.kind
                == .limitExceeded(
                    .assignBytes))
        #expect(failure("slice", long, [0, 11], context: context)?.kind == .limitExceeded(.assignBytes))
        let elements: LiquidValue = .array(Array(repeating: 1, count: 5))
        let one = FilterHarness.limited(FilterHarness.elementCost)
        #expect(failure("slice", elements, [0, 2], context: one)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("slice", elements, [0, 1], context: one) == nil)
    }
}
