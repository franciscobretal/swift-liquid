import Liquid
import LiquidTestSupport
import Testing

/// Random templates rendered with random data never crash, fail only with a `LiquidError`, never write more than
/// the output limit without throwing it, and render the same way every time.
@Suite("Renderer fuzzing")
struct RendererFuzzTests {
    private static let limits = LiquidLimits(
        maxPartialDepth: 4, maxLoopIterations: 2_000, maxRenderScore: 20_000, maxOutputBytes: 4_096,
        maxAssignBytes: 1_024)

    /// Partials that are themselves fragments of random-looking Liquid, including ones that render each other.
    private static let partials = Rendering.Partials([
        "p": "{% for x in b.c %}{{ x }}{% render 'q', a: x %}{% endfor %}", "q": "{{ a }}{% include 'p' %}",
        "s": "{% cycle 'x', 'y' %}{% increment k %}{% render 's' %}",
        "t": "{% assign a = self %}{{ o.a }}{{ o[b] | size }}{{ o | map: 'b' | join }}{% render 't', o: self %}",
    ])

    private static let pieces =
        RandomTemplates.pieces + [
            "(1..3)", "(1..999999)", "forloop.index", "tablerowloop.col", "'p'", "'q'", "'s'", "{% render 'p' %}",
            "{% include 'q' %}", "{% for i in (1..50) %}{% for j in (1..50) %}x{% endfor %}{% endfor %}",
            "(9223372036854775807..9223372036854775807)", "(-9223372036854775808..9223372036854775807)",
            "(1..9223372036854775807)", " offset: 9223372036854775807", " offset: 1", " offset: continue",
            " limit: 9223372036854775807", " limit: -9223372036854775808", " offset: -9223372036854775808",
            " cols: 2.5", "{% for i in (9223372036854775807..9223372036854775807) offset: 1 %}{{ i }}{% endfor %}",
            "{% tablerow i in (1..9223372036854775807) offset: 9223372036854775807 %}{% endtablerow %}",
            "c.parent", "c.child", "{{ c }}", "{% if c == c %}{% endif %}", "{% if 'x' contains c %}{% endif %}",
            "{% cycle c: 1 %}", "{% render 's' %}", "self", "self[a]", "self.b.c", "{{ self }}",
            "{% assign s = self %}", "s.a", "{% render 't', o: self %}", "{% include 'q', o: s %}", "| map: 'a'",
            "{% if self == s %}{% endif %}",
        ]

    private static func randomTemplate(_ generator: inout SplitMix64) -> String {
        let length = 1 + Int(generator.next() % 40)
        return (0..<length).map { _ in pieces[Int(generator.next() % UInt64(pieces.count))] }.joined()
    }

    private static func randomValue(_ generator: inout SplitMix64, depth: Int = 0) -> LiquidValue {
        let choice = generator.next() % (depth > 2 ? 6 : 8)
        switch choice {
        case 0: return .null
        case 1: return .bool(generator.next() % 2 == 0)
        case 2: return .int(Int(truncatingIfNeeded: generator.next()) % 7)
        case 3: return .double(Double(generator.next() % 100) / 8)
        case 4: return .string(RandomTemplates.pieces[Int(generator.next() % UInt64(RandomTemplates.pieces.count))])
        case 5: return .range(LiquidRange(Int(generator.next() % 5), Int(generator.next() % 9)))
        case 6: return .array((0..<Int(generator.next() % 4)).map { _ in randomValue(&generator, depth: depth + 1) })
        default:
            return .object(LiquidObject(["a", "b", "c"].map { ($0, randomValue(&generator, depth: depth + 1)) }))
        }
    }

    private static func globals(_ generator: inout SplitMix64) -> [String: LiquidValue] {
        let shape = Int(generator.next() % 3)
        return [
            "a": randomValue(&generator), "b": randomValue(&generator),
            "c": .drop(AnyLiquidDrop(CyclicFuzzDrop(shape: shape))),
        ]
    }

    private static func outcome(_ template: Template, _ globals: [String: LiquidValue]) -> String {
        do {
            let output = try template.render(globals, options: RenderOptions(now: 0))
            #expect(output.utf8.count <= limits.maxOutputBytes, "output past the limit without an error")
            return "ok " + output
        } catch let error as LiquidError {
            return "error \(error.kind) \(error.message) \(String(describing: error.location))"
        } catch {
            Issue.record("a non-Liquid error escaped: \(error)")
            return "foreign"
        }
    }

    @Test(arguments: [SyntaxMode.lax, .strict], [OutputEscaping.none, .html])
    func randomTemplatesWithRandomData(mode: SyntaxMode, escaping: OutputEscaping) {
        let environment = Environment(
            limits: Self.limits, syntax: mode, outputEscaping: escaping,
            partials: Self.partials)
        var generator = SplitMix64(seed: 0xF00D)
        for _ in 0..<1_500 {
            let source = Self.randomTemplate(&generator)
            guard let template = try? environment.parse(source) else {
                continue
            }
            let globals = Self.globals(&generator)
            let first = Self.outcome(template, globals)
            #expect(Self.outcome(template, globals) == first, "renders deterministically: \(source)")
        }
    }

    @Test func mutatedRealisticTemplates() {
        let environment = Environment(
            limits: Self.limits, syntax: .lax, partials: Self.partials)
        let seeds = [
            "{% for a in b limit: 2 %}{% if a.x == 1 and a.y %}{{ a }}{% else %}{% cycle 'x', 'y' %}{% endif %}{% endfor %}",
            "{% case a %}{% when 1, 2 or 3 %}{% render 'p' with a as y, k: 1 %}{% else %}{{ b[0] }}{% endcase %}",
            "{% tablerow i in (1..a) cols: 2 %}{% ifchanged %}{{ i }}{% endifchanged %}{% increment k %}{% endtablerow %}",
            "{% capture c %}{% for i in b offset: continue %}{{ forloop.parentloop }}{% break %}{% endfor %}{% endcapture %}{{ c }}",
            "{% assign s = self %}{% for a in b %}{{ self[a] }}{{ s | where: 'a' | map: 'b' }}{% render 't', o: s %}{% endfor %}",
        ]
        var generator = SplitMix64(seed: 0xBEEF)
        for _ in 0..<1_500 {
            let seed = seeds[Int(generator.next() % UInt64(seeds.count))]
            let source = RandomTemplates.mutate(seed, &generator)
            guard let template = try? environment.parse(source) else {
                continue
            }
            let globals = Self.globals(&generator)
            #expect(Self.outcome(template, globals) == Self.outcome(template, globals))
        }
    }
}

/// A drop whose plain value contains the drop itself, so that every walk over values meets a cycle.
private final class CyclicFuzzDrop: LiquidDrop {
    let shape: Int

    init(shape: Int) {
        self.shape = shape
    }

    func value(for key: String) -> LiquidValue? {
        key == "self" ? .drop(AnyLiquidDrop(self)) : nil
    }

    func toLiquid() -> LiquidValue? {
        let me = LiquidValue.drop(AnyLiquidDrop(self))
        switch shape {
        case 0: return .object(["parent": me, "child": me])
        case 1: return .array([me, me, me])
        default: return me
        }
    }
}
