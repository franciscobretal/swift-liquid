import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering assign, capture, echo and liquid")
struct AssignRenderingTests {
    private let shout = Filter(name: "shout") { input, _ in .string(input.outputText.uppercased()) }

    @Test(arguments: [
        ("{% assign a = 'x' %}{{ a }}", "x"),
        ("{% assign a = list %}{{ a[1] }}", "2"),
        ("{% assign a.b = 1 %}{{ a.b }}|{{ ['a.b'] }}", "|1"),
        ("{% for i in (1..2) %}{% assign a = i %}{% endfor %}{{ a }}", "2"),
        ("{% if true %}{% assign a = 1 %}{% endif %}{{ a }}", "1"),
        ("{% assign r = (1..3) %}{% for i in r %}{{ i }}{% endfor %}", "123"),
        ("{% assign x = empty %}{% if '' == x %}T{% endif %}", "T"),
        ("{% capture c %}a{{ 1 }}b{% endcapture %}{{ c }}", "a1b"),
        ("{% capture c %}{% capture d %}in{% endcapture %}out{% endcapture %}{{ c }}{{ d }}", "outin"),
        ("{% for i in (1..3) %}{% capture c %}{{ i }}{% continue %}x{% endcapture %}{% endfor %}{{ c }}", "3"),
        ("{% echo 'a' %}{% echo list | shout %}", "a123"),
        ("{% liquid\nassign a = 'b'\necho a\n%}", "b"),
        ("{% liquid\nfor i in (1..3)\nif i == 2\nbreak\nendif\necho i\nendfor\n%}", "1"),
    ])
    func assignments(source: String, expected: String) throws {
        let environment = Rendering.environment(filters: [shout])
        #expect(try Rendering.render(source, ["list": [1, 2, 3]], in: environment) == expected)
    }

    @Test func filtersReceiveTheirArgumentsAndTheContext() throws {
        let inspect = Filter(name: "inspect") { input, arguments, context in
            let keywords = arguments.keyword.map { "\($0.key)=\($0.value.outputText)" }.joined(separator: ",")
            let positional = arguments.positional.map(\.outputText).joined(separator: ",")
            return .string("\(input.outputText)|\(positional)|\(keywords)|\(context.now)|\(context.utcOffset)")
        }
        let environment = Rendering.environment(filters: [inspect])
        let output = try Rendering.render(
            "{{ 'in' | inspect: 1, x, k: 'v', j: x }}", ["x": 2], in: environment,
            options: RenderOptions(now: 7, utcOffset: 3_600))
        #expect(output == "in|1,2|k=v,j=2|7.0|3600")
    }
}
