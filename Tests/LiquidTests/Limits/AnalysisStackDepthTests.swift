import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Analysing and walking a template nested to the parse depth limit, and following partials nested to the partial
/// depth limit, must fit in the 512 KiB stack of a secondary thread, in debug builds too. A failure here is a crash
/// of the test process, not a failed expectation.
@Suite("Analysis stack depth")
struct AnalysisStackDepthTests {
    private struct Counter: TemplateVisitor {
        var count = 0

        mutating func visit(_ node: SyntaxNode) -> VisitAction {
            count += node.expressions.count + 1
            return .visitChildren
        }
    }

    private static let depth = LiquidLimits.maxSafeParseDepth

    private static func onSmallStack(_ body: @escaping @Sendable () -> Int) async -> Int {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: body())
            }
            thread.stackSize = TestStack.size(512 * 1024)
            thread.start()
        }
    }

    private static func work(_ template: Template) -> Int {
        var counter = Counter()
        template.walk(&counter)
        return template.analyze(followingPartials: true).variables.count + counter.count
    }

    @Test(arguments: StackDepthTests.sources)
    func analysingAtTheParseDepthLimitFitsASmallStack(name: String, source: String) async throws {
        let environment = Environment(
            limits: LiquidLimits(maxParseDepth: Self.depth, maxRenderDuration: nil), syntax: .lax)
        let template = try environment.parse(source)
        #expect(await Self.onSmallStack { Self.work(template) } > 0, "\(name)")
    }

    @Test func customBlocksAtTheParseDepthLimitFitASmallStack() async throws {
        let depth = Self.depth
        let source =
            String(repeating: "{% repeat n %}{% only_if a %}", count: depth / 2) + "{{ x }}"
            + String(repeating: "{% endonly_if %}{% endrepeat %}", count: depth / 2)
        let environment = try ExtensionTesting.environment(
            limits: LiquidLimits(maxParseDepth: depth, maxRenderDuration: nil))
        let template = try environment.parse(source)
        #expect(await Self.onSmallStack { Self.work(template) } > 0)
    }

    @Test func partialsNestedToTheirLimitEachAtTheParseDepthLimitFitASmallStack() async throws {
        let depth = Self.depth
        let nest = { (inner: String) in
            String(repeating: "{% if a %}", count: depth - 1) + inner
                + String(repeating: "{% endif %}", count: depth - 1)
        }
        let partials = Dictionary(uniqueKeysWithValues: (0..<64).map { ("p\($0)", nest("{% include 'p\($0 + 1)' %}")) })
        let limits = LiquidLimits(maxParseDepth: depth, maxPartialDepth: 64, maxRenderDuration: nil)
        let environment = Rendering.environment(.strict, limits: limits, partials: partials)
        let template = try environment.parse(nest("{% render 'p0' %}"))
        #expect(await Self.onSmallStack { Self.work(template) } > 0)
    }

    @Test func partialArgumentsNestedToTheParseDepthLimitFitASmallStack() async throws {
        let depth = Self.depth - 1
        let path = String(repeating: "a[", count: depth) + "a" + String(repeating: "]", count: depth)
        let range = (0..<depth).reduce("1") { inner, _ in "(\(inner)..b)" }
        let source = "{% render 'p', x: \(path), y: \(range) %}{% include 'p' with \(range) for \(path) %}"
        let limits = LiquidLimits(maxParseDepth: Self.depth, maxRenderDuration: nil)
        let environment = Rendering.environment(.lax, limits: limits, partials: ["p": "{% include 'q', w: \(range) %}"])
        let template = try environment.parse(source)
        let hashed = await Self.onSmallStack {
            var hasher = Hasher()
            hasher.combine(template.analyze(followingPartials: true))
            return hasher.finalize() == 0 ? 1 : 2
        }
        #expect(hashed > 0)
        #expect(await Self.onSmallStack { Self.work(template) } > 0)
    }
}
