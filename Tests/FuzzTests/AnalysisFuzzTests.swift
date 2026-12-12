import Liquid
import LiquidTestSupport
import Testing

/// Analysing random and mutated templates, with their partials drawn from the same vocabulary, never crashes, gives
/// the same answer twice, and locates every entry inside the source it came from.
@Suite("Analysis fuzzing")
struct AnalysisFuzzTests {
    private static let partialNames = ["p", "s", "a", "x"]

    private func partials(_ generator: inout SplitMix64) -> [String: String] {
        var sources: [String: String] = [:]
        for name in Self.partialNames {
            let body = RandomTemplates.template(&generator, length: 1 + Int(generator.next() % 30))
            sources[name] = body + "{% include '\(Self.partialNames[Int(generator.next() % 4)])' %}"
        }
        return sources
    }

    private func checkProperties(_ source: String, partials: [String: String]) {
        let environment = Rendering.environment(.lax, limits: LiquidLimits(maxRenderScore: 20_000), partials: partials)
        guard let template = try? environment.parse(source, name: "fuzz") else {
            return
        }
        let analysis = template.analyze(followingPartials: true)
        #expect(analysis == template.analyze(followingPartials: true), "\(source)")
        #expect(template.analyze().problems.isEmpty)
        var sizes = partials.mapValues(\.utf8.count)
        sizes["fuzz"] = source.utf8.count
        let locations =
            analysis.variables.map(\.location) + analysis.filters.map(\.location) + analysis.tags.map(\.location)
            + analysis.partials.map(\.location) + analysis.problems.map(\.location)
        for location in locations {
            let size = sizes[location.templateName] ?? -1
            #expect((0...size).contains(location.offset) && location.line >= 1 && location.column >= 1, "\(source)")
        }
        var visitor = CountingVisitor()
        template.walk(&visitor)
        #expect(visitor.entered == visitor.left)
    }

    private struct CountingVisitor: TemplateVisitor {
        var entered = 0
        var left = 0

        mutating func visit(_ node: SyntaxNode) -> VisitAction {
            entered += 1
            _ = node.expressions
            return entered % 7 == 0 ? .skipChildren : .visitChildren
        }

        mutating func leave(_ node: SyntaxNode) {
            left += 1
        }
    }

    @Test(arguments: 0..<4)
    func randomTemplatesAndPartials(batch: UInt64) {
        var generator = SplitMix64(seed: 0xA7A1 + batch)
        for _ in 0..<300 {
            let partials = partials(&generator)
            let source = RandomTemplates.template(&generator, length: 1 + Int(generator.next() % 40))
            checkProperties(source + "{% render 'p' %}{% include 's' %}", partials: partials)
        }
    }

    @Test func mutatedRealisticTemplates() {
        let seeds = [
            "{% for a in b limit: 2 %}{% if a.x == 1 and a.y %}{{ a | upcase }}{% else %}{% cycle 'x', 'y' %}{% endif %}{% endfor %}",
            "{% case x %}{% when 1, 2 or 3 %}{% render 'p' with x as y, k: 1 %}{% else %}{% include s %}{% endcase %}",
            "{% liquid\nassign a = b | upcase\nif a\necho a\nendif\n%}{% capture c %}{{- a[c] -}}{% endcapture %}",
            "{% tablerow i in (1..n) cols: 2 %}{% include 'a' for i %}{% increment k %}{% endtablerow %}",
            "{% assign self = x %}{{ self.self[a].b }}{% render 'p', self: self, o: self[0] %}{% increment self %}",
        ]
        var generator = SplitMix64(seed: 0xA7A2)
        for _ in 0..<1_000 {
            let partials = partials(&generator)
            let seed = seeds[Int(generator.next() % UInt64(seeds.count))]
            checkProperties(RandomTemplates.mutate(seed, &generator), partials: partials)
        }
    }
}
