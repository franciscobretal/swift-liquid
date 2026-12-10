import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// The reader never recurses, and its depth limit bounds the value it builds, which is freed, compared, hashed and
/// rendered recursively. A failure of a small-stack test is a crash of the test process, not a failed expectation.
@Suite("JSON depth")
struct JSONDepthTests {
    private static let smallStack = 512 * 1024

    private static func nested(_ depth: Int, array: Bool) -> String {
        let open = array ? "[" : "{\"a\":"
        let close = array ? "]" : "}"
        return String(repeating: open, count: depth) + "1" + String(repeating: close, count: depth)
    }

    /// Runs `body` on a thread with a 512 KiB stack.
    private func onSmallStack<Value: Sendable>(_ body: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: body())
            }
            thread.stackSize = Self.smallStack
            thread.start()
        }
    }

    private func readOnSmallStack(_ json: String, maxDepth: Int = LiquidValue.defaultMaxDecodingDepth) async
        -> LiquidJSONError?
    {
        await onSmallStack { JSONHarness.error(json, maxDepth: maxDepth) }
    }

    /// Everything that recurses over a value, at the deepest nesting a host can ask for. A template that prints or
    /// compares a value nested deeper than 64 levels fails with a render error of its own.
    @Test(arguments: [false, true])
    func aValueAtTheCeilingIsReadComparedHashedRenderedAndFreedOnASmallStack(array: Bool) async {
        let json = Self.nested(LiquidValue.maxSafeDecodingDepth, array: array)
        let output = await onSmallStack { () -> String? in
            guard let value = JSONHarness.value(json), let copy = JSONHarness.value(json), value == copy,
                value.hashValue == copy.hashValue
            else {
                return nil
            }
            let environment = Environment()
            let compared = try? environment.parse("{% if value == copy %}{% endif %}").render([
                "value": value, "copy": copy,
            ])
            let size = try? environment.parse("{{ value | size }}").render(["value": value])
            return compared == nil ? size : nil
        }
        #expect(output == "1")
    }

    @Test(arguments: [false, true])
    func readingOnePastTheDefaultLimitThrows(array: Bool) async {
        let error = await readOnSmallStack(Self.nested(LiquidValue.defaultMaxDecodingDepth + 1, array: array))
        #expect(error?.kind == .depthExceeded)
        #expect(error?.offset == (array ? 128 : 640))
        #expect(error?.message == "Arrays and objects are nested deeper than the limit of 128 levels")
    }

    /// A host cannot raise the limit past the ceiling: the value would be read, then crash whatever recursed over it.
    @Test(arguments: [Int.max, 129, 100_000])
    func aLimitAboveTheCeilingIsClampedToIt(maxDepth: Int) async {
        let error = await readOnSmallStack(Self.nested(100_000, array: true), maxDepth: maxDepth)
        #expect(error?.kind == .depthExceeded)
        #expect(error?.offset == LiquidValue.maxSafeDecodingDepth)
        #expect(error?.message == "Arrays and objects are nested deeper than the limit of 128 levels")
        #expect(JSONHarness.value(Self.nested(128, array: false), maxDepth: maxDepth) != nil)
    }

    /// A document nested far deeper than any limit fails without recursing, at the first bracket past the limit.
    @Test func aHostileDepthFailsWithoutRecursing() async {
        let error = await readOnSmallStack(String(repeating: "[", count: 1_000_000))
        #expect(error?.kind == .depthExceeded)
        #expect(error?.offset == 128)
    }

    @Test func theLimitCanBeLowered() throws {
        #expect(try LiquidValue(json: Self.nested(3, array: true), maxDepth: 3) == [[[1]]])
        #expect(JSONHarness.error(Self.nested(4, array: true), maxDepth: 3)?.offset == 3)
        #expect(JSONHarness.error(Self.nested(4, array: false), maxDepth: 3)?.offset == 15)
        #expect(JSONHarness.value("[[],[],{}]", maxDepth: 2) != nil)
        #expect(JSONHarness.error("[[[]]]", maxDepth: 2)?.kind == .depthExceeded)
    }

    @Test func depthZeroAcceptsOnlyScalars() {
        #expect(JSONHarness.value("\"text\"", maxDepth: 0) == "text")
        #expect(JSONHarness.value("1", maxDepth: -1) == 1)
        #expect(JSONHarness.error("[]", maxDepth: 0)?.kind == .depthExceeded)
        let error = JSONHarness.error("{}", maxDepth: -5)
        #expect(error?.message == "Arrays and objects are nested deeper than the limit of 0 levels")
    }

    @Test func siblingsDoNotAddDepth() throws {
        let json = "[" + Array(repeating: Self.nested(127, array: true), count: 50).joined(separator: ",") + "]"
        guard case .array(let elements) = try LiquidValue(json: json) else {
            Issue.record("expected an array")
            return
        }
        #expect(elements.count == 50)
    }
}
