import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Rendering at the nesting limits must fit in the stack of a secondary thread. A failure here is a crash of the
/// test process, not a failed expectation.
///
/// Release builds fit in 512 KiB, the size of a secondary thread on Darwin. Debug builds keep every temporary in its
/// own stack slot and take about twice as much, so they are checked against 1 MiB.
@Suite("Render stack depth")
struct RenderStackDepthTests {
    #if DEBUG
        private static let stackSize = TestStack.size(1_024 * 1_024)
    #else
        private static let stackSize = TestStack.size(512 * 1_024)
    #endif

    private static let depth = LiquidLimits.maxSafeParseDepth
    private static let deepPath =
        String(repeating: "a[", count: depth - 2) + "k" + String(repeating: "]", count: depth - 2)

    private static let blocks: [(String, String)] = [
        ("{% for i in (1..1) %}", "{% endfor %}"), ("{% if true %}", "{% endif %}"),
        ("{% case 1 %}{% when 1 %}", "{% endcase %}"), ("{% capture c %}", "{% endcapture %}"),
        ("{% tablerow i in (1..1) %}", "{% endtablerow %}"), ("{% unless false %}", "{% endunless %}"),
        ("{% ifchanged %}", "{% endifchanged %}"),
    ]

    private func renderOnSmallStack(_ template: Template) async -> LiquidError? {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                do {
                    _ = try template.render(["a": ["k": "k"], "k": "k", "list": [1]])
                    continuation.resume(returning: nil)
                } catch {
                    continuation.resume(returning: error as? LiquidError)
                }
            }
            thread.stackSize = Self.stackSize
            thread.start()
        }
    }

    private static func nested(_ block: (String, String), _ count: Int, around inner: String) -> String {
        String(repeating: block.0, count: count) + inner + String(repeating: block.1, count: count)
    }

    @Test(arguments: 0..<blocks.count)
    func blocksAndExpressionsAtTheLimit(block: Int) async throws {
        let source = Self.nested(Self.blocks[block], Self.depth, around: "{{ \(Self.deepPath) }}")
        let environment = Environment(limits: LiquidLimits(maxParseDepth: Self.depth, maxRenderDuration: nil))
        let error = await renderOnSmallStack(try environment.parse(source))
        #expect(error == nil, "\(Self.blocks[block].0): \(String(describing: error))")
    }

    /// The ways a partial renders the next: each keeps its own frames on the stack while the next renders.
    private static let calls = [
        "{% render 'p' %}", "{% include 'p' %}", "{% render 'p' for list %}", "{% include 'p' for list %}",
        "{% render 'p' for list as item, x: 1 %}",
    ]

    @Test(arguments: 0..<blocks.count, 0..<calls.count)
    func partialChainsStopAtTheNestingLimit(block: Int, call: Int) async throws {
        let partial = Self.nested(Self.blocks[block], 40, around: Self.calls[call] + "{{ \(Self.deepPath) }}")
        let environment = Environment(
            limits: LiquidLimits(maxParseDepth: Self.depth, maxPartialDepth: 1_000, maxRenderDuration: nil),
            partials: ChainedPartials(source: partial))
        let first = Self.calls[call].replacingOccurrences(of: "'p'", with: "'p0'")
        let error = await renderOnSmallStack(try environment.parse(first))
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message.hasPrefix("Nesting too deep") == true, "\(String(describing: error))")
    }

    /// `tablerow` keeps the largest frames on the stack of the standard blocks.
    @Test func recursionThroughOnePartialStopsAtTheNestingLimit() async throws {
        let partial =
            String(repeating: "{% tablerow i in (1..1) %}", count: 100) + "{% render 'self' %}"
            + String(repeating: "{% endtablerow %}", count: 100)
        let environment = Environment(
            limits: LiquidLimits(maxParseDepth: Self.depth, maxPartialDepth: 1_000, maxRenderDuration: nil),
            partials: SelfPartial(source: partial))
        let error = await renderOnSmallStack(try environment.parse("{% render 'self' %}"))
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message.hasPrefix("Nesting too deep") == true)
    }
}

/// A partial that renders itself.
private struct SelfPartial: PartialSource {
    let source: String

    func partial(named name: String) throws -> PartialContent? {
        .source(source)
    }
}

/// Partials `p0`, `p1`, … each rendering the next, so that a chain is never a cycle.
private struct ChainedPartials: PartialSource {
    let source: String

    func partial(named name: String) throws -> PartialContent? {
        let next = (Int(name.dropFirst()) ?? 0) + 1
        return .source(source.replacingOccurrences(of: "'p'", with: "'p\(next)'"))
    }
}
