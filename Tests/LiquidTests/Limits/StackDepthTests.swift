import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Parsing at the depth limit must fit in the stack of a secondary thread, which is 512 KiB on Darwin, in debug
/// builds too. A failure here is a crash of the test process, not a failed expectation.
@Suite("Stack depth")
struct StackDepthTests {
    private static let smallStack = TestStack.size(512 * 1024)

    private func parseOnSmallStack(_ source: String, _ mode: SyntaxMode, maxParseDepth: Int) async -> LiquidError? {
        let environment = Environment(
            limits: LiquidLimits(maxParseDepth: maxParseDepth, maxRenderDuration: nil), syntax: mode)
        return await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: Self.parseError(environment, source))
            }
            thread.stackSize = Self.smallStack
            thread.start()
        }
    }

    private static func parseError(_ environment: Environment, _ source: String) -> LiquidError? {
        do {
            _ = try environment.parse(source)
            return nil
        } catch let error as LiquidError {
            return error
        } catch {
            return LiquidError(kind: .render, message: "\(error)", location: nil)
        }
    }

    private static let depth = LiquidLimits.maxSafeParseDepth

    static let sources: [(String, String)] = [
        ("blocks", String(repeating: "{% if a %}", count: depth) + String(repeating: "{% endif %}", count: depth)),
        (
            "mixed blocks",
            String(repeating: "{% for a in b %}{% case a %}{% when 1 %}", count: depth / 2)
                + String(repeating: "{% endcase %}{% endfor %}", count: depth / 2)
        ),
        (
            "strict paths",
            "{{ " + String(repeating: "a[", count: depth - 1) + "a" + String(repeating: "]", count: depth - 1) + " }}"
        ),
        (
            "strict ranges",
            "{{ " + String(repeating: "(", count: depth - 1) + "1" + String(repeating: "..1)", count: depth - 1) + " }}"
        ),
        (
            "lax paths",
            "{{ ," + String(repeating: "[", count: depth - 1) + "a" + String(repeating: "]", count: depth - 1) + " }}"
        ),
        (
            "blocks around expressions",
            String(repeating: "{% if a %}", count: depth - 1) + "{{ " + String(repeating: "a[", count: depth - 1) + "a"
                + String(repeating: "]", count: depth - 1) + " }}" + String(repeating: "{% endif %}", count: depth - 1)
        ),
        ("lax ranges", "{{ ," + (0..<(depth - 1)).reduce("1") { inner, _ in "(\(inner)..1)" } + " }}"),
        (
            "filter arguments",
            "{{ x | default: " + String(repeating: "a[", count: depth - 1) + "a"
                + String(repeating: "]", count: depth - 1) + " }}"
        ),
    ]

    @Test(arguments: sources)
    func parsingAtTheLimitFitsASmallStack(name: String, source: String) async {
        for mode in [SyntaxMode.strict, .lax] {
            let error = await parseOnSmallStack(source, mode, maxParseDepth: Self.depth)
            #expect(error?.kind != .render, "\(name) in \(mode): \(String(describing: error))")
        }
    }

    @Test func depthsAboveTheSafeMaximumAreClamped() async {
        let depth = LiquidLimits.maxSafeParseDepth + 1
        let source = String(repeating: "{% if a %}", count: depth) + String(repeating: "{% endif %}", count: depth)
        let error = await parseOnSmallStack(source, .strict, maxParseDepth: 1_000_000)
        #expect(error?.kind == .limitExceeded(.parseDepth))
        #expect(error?.message == "Nesting too deep: the limit is \(LiquidLimits.maxSafeParseDepth) levels")
    }
}
