import Liquid
import LiquidTestSupport
import Testing

/// Random and mutated templates never crash the parser, fail only with a `LiquidError`, and parse the same way
/// every time and in agreeing ways across syntax modes.
@Suite("Parser fuzzing")
struct ParserFuzzTests {
    /// What parsing produced: the tree's dump, or the error's kind and message.
    private func outcome(_ source: String, _ mode: SyntaxMode) -> String {
        do {
            return "ok " + ASTDump.template(try TestEnvironments.environment(mode).parse(source))
        } catch let error as LiquidError {
            return "error \(error.kind) \(error.message) \(String(describing: error.location))"
        } catch {
            Issue.record("a non-Liquid error escaped: \(error)")
            return "foreign"
        }
    }

    private func checkProperties(_ source: String) {
        let strict = outcome(source, .strict)
        let lax = outcome(source, .lax)
        let warn = outcome(source, .warn)
        #expect(outcome(source, .strict) == strict, "parsing is deterministic")
        #expect(warn == lax, "warn mode parses as lax mode does: \(source)")
        if strict.hasPrefix("ok") {
            #expect(lax == strict, "lax mode agrees with strict mode on valid markup: \(source)")
        }
    }

    @Test(arguments: 0..<8)
    func randomTemplatesFromLiquidVocabulary(batch: UInt64) {
        var generator = SplitMix64(seed: 0x5EED + batch)
        for _ in 0..<500 {
            checkProperties(RandomTemplates.template(&generator, length: 1 + Int(generator.next() % 40)))
        }
    }

    @Test(arguments: 0..<4)
    func randomBytes(batch: UInt64) {
        var generator = SplitMix64(seed: 0xB17E5 + batch)
        for _ in 0..<500 {
            checkProperties(RandomTemplates.bytes(&generator, length: Int(generator.next() % 120)))
        }
    }

    @Test func mutatedRealisticTemplates() {
        let seeds = [
            "{% for a in b limit: 2 %}{% if a.x == 1 and a.y %}{{ a | upcase }}{% else %}{% cycle 'x', 'y' %}{% endif %}{% endfor %}",
            "{% case x %}{% when 1, 2 or 3 %}{% render 'p' with x as y, k: 1 %}{% else %}{% raw %}{{ }}{% endraw %}{% endcase %}",
            "{% liquid\nassign a = b | upcase\nif a\necho a\nendif\n%}{% capture c %}{{- a -}}{% endcapture %}",
            "{% tablerow i in (1..n) cols: 2 %}{% comment %}x{% endcomment %}{% increment k %}{% endtablerow %}",
        ]
        var generator = SplitMix64(seed: 0xA11CE)
        for _ in 0..<1_000 {
            let seed = seeds[Int(generator.next() % UInt64(seeds.count))]
            checkProperties(RandomTemplates.mutate(seed, &generator))
        }
    }

    @Test func randomDeepNestingFailsWithTheLimit() {
        var generator = SplitMix64(seed: 0xDEE9)
        let openers = ["{% if a %}", "{% for a in b %}", "{% unless a %}", "{% capture a %}", "{% liquid if a\n"]
        for _ in 0..<20 {
            let depth = 101 + Int(generator.next() % 5_000)
            let source = (0..<depth).map { _ in openers[Int(generator.next() % UInt64(openers.count))] }.joined()
            let error = TestEnvironments.parseError(source)
            #expect(error?.kind == .limitExceeded(.parseDepth) || error?.kind == .syntax)
        }
    }

    @Test func randomDeepExpressionsFailWithTheLimit() {
        var generator = SplitMix64(seed: 0xE4E9)
        let openers = ["[", "(", "a[", "(a.."]
        for _ in 0..<20 {
            let depth = 101 + Int(generator.next() % 20_000)
            let body = (0..<depth).map { _ in openers[Int(generator.next() % UInt64(openers.count))] }.joined()
            for mode in [SyntaxMode.strict, .lax] {
                #expect(TestEnvironments.parseError("{{ \(body) }}", mode)?.kind == .limitExceeded(.parseDepth))
            }
        }
    }
}
