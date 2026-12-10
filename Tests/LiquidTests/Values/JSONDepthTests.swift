import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// The reader never recurses, and its depth limit bounds the value it builds, which is freed, compared and rendered
/// recursively. A failure of the small-stack test is a crash of the test process, not a failed expectation.
@Suite("JSON depth")
struct JSONDepthTests {
    private static let smallStack = 512 * 1024

    private static func nested(_ depth: Int, array: Bool) -> String {
        let open = array ? "[" : "{\"a\":"
        let close = array ? "]" : "}"
        return String(repeating: open, count: depth) + "1" + String(repeating: close, count: depth)
    }

    private func readOnSmallStack(_ json: String) async -> Result<LiquidValue, any Error> {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                let result = Result { try LiquidValue(json: json) }
                continuation.resume(returning: result)
            }
            thread.stackSize = Self.smallStack
            thread.start()
        }
    }

    @Test(arguments: [false, true])
    func readingAtTheDefaultLimitFitsASmallStack(array: Bool) async throws {
        let value = try await readOnSmallStack(Self.nested(LiquidValue.defaultMaxDecodingDepth, array: array)).get()
        #expect(value != .null)
    }

    @Test(arguments: [false, true])
    func readingOnePastTheDefaultLimitThrows(array: Bool) async throws {
        let json = Self.nested(LiquidValue.defaultMaxDecodingDepth + 1, array: array)
        let result = await readOnSmallStack(json)
        guard case .failure(let error as LiquidJSONError) = result else {
            Issue.record("expected a LiquidJSONError, got \(result)")
            return
        }
        #expect(error.kind == .depthExceeded)
        #expect(error.offset == (array ? 128 : 640))
        #expect(error.message == "Arrays and objects are nested deeper than the limit of 128 levels")
    }

    /// A document nested far deeper than any limit fails without recursing, at the first bracket past the limit.
    @Test func aHostileDepthFailsWithoutRecursing() async throws {
        let json = String(repeating: "[", count: 1_000_000)
        let result = await readOnSmallStack(json)
        guard case .failure(let error as LiquidJSONError) = result else {
            Issue.record("expected a LiquidJSONError, got \(result)")
            return
        }
        #expect(error.kind == .depthExceeded)
        #expect(error.offset == 128)
    }

    @Test func theLimitIsAParameter() throws {
        #expect(try LiquidValue(json: Self.nested(3, array: true), maxDepth: 3) == [[[1]]])
        #expect(JSONHarness.error(Self.nested(4, array: true), maxDepth: 3)?.offset == 3)
        #expect(JSONHarness.error(Self.nested(4, array: false), maxDepth: 3)?.offset == 15)
        #expect(JSONHarness.value(Self.nested(300, array: false), maxDepth: 300) != nil)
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
