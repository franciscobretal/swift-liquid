import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Custom blocks keep host frames on the stack while their bodies render: nesting them at every limit must still fit
/// the stack of a secondary thread. A failure here is a crash of the test process, not a failed expectation.
@Suite("Custom block stack depth")
struct CustomBlockStackTests {
    #if DEBUG
        private static let stackSize = TestStack.size(1_024 * 1_024)
    #else
        private static let stackSize = TestStack.size(512 * 1_024)
    #endif

    private static let depth = LiquidLimits.maxSafeParseDepth

    private static let blocks: [(String, String)] = [
        ("{% repeat 1 %}", "{% endrepeat %}"), ("{% only_if true %}", "{% endonly_if %}"),
        ("{% loud_block %}", "{% endloud_block %}"),
    ]

    private func renderOnSmallStack(_ template: Template) async -> LiquidError? {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                do {
                    _ = try template.render(["a": ["k": "k"], "k": "k"])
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

    /// A custom body takes two levels of the render's nesting, so half the deepest nesting renders.
    @Test(arguments: 0..<blocks.count)
    func blocksAtTheRenderNestingLimit(block: Int) async throws {
        let deepPath =
            String(repeating: "a[", count: Self.depth - 2) + "k" + String(repeating: "]", count: Self.depth - 2)
        let environment = try ExtensionTesting.environment(
            limits: LiquidLimits(maxParseDepth: Self.depth, maxRenderDuration: nil))
        let fits = Self.nested(Self.blocks[block], 79, around: "{{ \(deepPath) }}")
        let error = await renderOnSmallStack(try environment.parse(fits))
        #expect(error == nil, "\(Self.blocks[block].0): \(String(describing: error))")
        let deepest = Self.nested(Self.blocks[block], Self.depth, around: "{{ \(deepPath) }}")
        let tooDeep = await renderOnSmallStack(try environment.parse(deepest))
        #expect(tooDeep?.kind == .limitExceeded(.partialDepth))
    }

    @Test(arguments: 0..<blocks.count)
    func recursionThroughAPartialStopsAtTheNestingLimit(block: Int) async throws {
        let partial = Self.nested(Self.blocks[block], 100, around: "{% render 'self' %}")
        let environment = try ExtensionTesting.environment(
            limits: LiquidLimits(maxParseDepth: Self.depth, maxPartialDepth: 1_000, maxRenderDuration: nil),
            partials: ["self": partial])
        let error = await renderOnSmallStack(try environment.parse("{% render 'self' %}"))
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message.hasPrefix("Nesting too deep") == true)
    }

    /// A partial a custom tag renders keeps the tag's frames on the stack below it, as a custom body does.
    @Test(arguments: 0..<blocks.count, ["{% component 'self' %}", "{% layout 'self' %}x{% endlayout %}"])
    func recursionThroughACustomTagsPartialStopsAtTheNestingLimit(block: Int, call: String) async throws {
        let partial = Self.nested(Self.blocks[block], 100, around: call)
        let environment = try ExtensionTesting.environment(
            limits: LiquidLimits(maxParseDepth: Self.depth, maxPartialDepth: 1_000, maxRenderDuration: nil),
            partials: ["self": partial])
        let error = await renderOnSmallStack(try environment.parse(call))
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message.hasPrefix("Nesting too deep") == true)
    }

    @Test(arguments: ["{% component 'self' %}", "{% layout 'self' %}x{% endlayout %}"])
    func recursionThroughOnlyCustomTagsPartialsStopsAtTheNestingLimit(call: String) async throws {
        let environment = try ExtensionTesting.environment(
            limits: LiquidLimits(maxParseDepth: Self.depth, maxPartialDepth: 1_000, maxRenderDuration: nil),
            partials: ["self": call])
        let error = await renderOnSmallStack(try environment.parse(call))
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message.hasPrefix("Nesting too deep") == true)
    }
}
