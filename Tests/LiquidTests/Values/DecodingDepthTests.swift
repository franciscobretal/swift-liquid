import Foundation
import Liquid
import Testing

/// Decoding nests one call per level of the document, so the depth cap is what keeps hostile JSON from exhausting
/// the stack. A failure of the small-stack test is a crash of the test process, not a failed expectation.
@Suite("Decoding depth")
struct DecodingDepthTests {
    private static let smallStack = 512 * 1024

    static func nested(_ depth: Int, array: Bool) -> Data {
        let open = array ? "[" : "{\"a\":"
        let close = array ? "]" : "}"
        return Data((String(repeating: open, count: depth) + "1" + String(repeating: close, count: depth)).utf8)
    }

    private static func decode(_ data: Data, maxDepth: Int? = nil) -> Result<LiquidValue, any Error> {
        let decoder = JSONDecoder()
        decoder.userInfo.liquidMaxDecodingDepth = maxDepth
        return Result { try decoder.decode(LiquidValue.self, from: data) }
    }

    private func decodeOnSmallStack(_ data: Data) async -> Result<LiquidValue, any Error> {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: Self.decode(data))
            }
            thread.stackSize = Self.smallStack
            thread.start()
        }
    }

    @Test(arguments: [false, true])
    func decodingAtTheDefaultCapFitsASmallStack(array: Bool) async throws {
        let depth = LiquidValue.defaultMaxDecodingDepth
        let value = try await decodeOnSmallStack(Self.nested(depth, array: array)).get()
        #expect(value != .null)
    }

    @Test(arguments: [false, true])
    func decodingPastTheDefaultCapThrows(array: Bool) async {
        let result = await decodeOnSmallStack(Self.nested(LiquidValue.defaultMaxDecodingDepth + 1, array: array))
        guard case .failure(let error) = result, case DecodingError.dataCorrupted = error else {
            Issue.record("expected dataCorrupted, got \(result)")
            return
        }
    }

    @Test func theCapIsConfigurable() throws {
        #expect(throws: DecodingError.self) { try Self.decode(Self.nested(4, array: true), maxDepth: 3).get() }
        let value = try Self.decode(Self.nested(3, array: true), maxDepth: 3).get()
        #expect(value == [[[1]]])
        #expect(try Self.decode(Self.nested(200, array: false), maxDepth: 300).get() != .null)
    }

    @Test func theUserInfoPropertyReadsBack() {
        var userInfo: [CodingUserInfoKey: any Sendable] = [:]
        #expect(userInfo.liquidMaxDecodingDepth == nil)
        userInfo.liquidMaxDecodingDepth = 7
        #expect(userInfo.liquidMaxDecodingDepth == 7)
        userInfo.liquidMaxDecodingDepth = nil
        #expect(userInfo.isEmpty)
    }
}
