import Foundation
import Liquid
import Testing

/// The samples of README.md, in the order they appear there.
@Suite("README samples")
struct ReadmeSampleTests {
    @Test func atAGlance() throws {
        let environment = Environment()
        let template = try environment.parse("Hello, {{ author.name }}.", name: "greeting")
        let output = try template.render(["author": ["name": "Ada"]])
        // Hello, Ada.
        #expect(output == "Hello, Ada.")
    }

    @Test func quickStart() throws {
        let environment = Environment()

        let source = """
            <article>
              <h1>{{ post.title }}</h1>
              {% if post.tags.size > 0 %}
                <ul>{% for tag in post.tags %}<li>{{ tag }}</li>{% endfor %}</ul>
              {% endif %}
            </article>
            """

        do {
            let template = try environment.parse(source, name: "posts/show")
            #expect(template.name == "posts/show")
            // Cache `template` and render it as often as needed.
            let html = try template.render([
                "post": ["title": "Parsing Liquid in Swift", "tags": ["swift", "liquid"]]
            ])
            print(html)
            #expect(html.contains("<h1>Parsing Liquid in Swift</h1>"))
            #expect(html.contains("<ul><li>swift</li><li>liquid</li></ul>"))
        } catch let error as LiquidError {
            Issue.record(error)
            print(error)
        }
    }

    @Test func renderOptions() throws {
        let environment = Environment()
        let options = RenderOptions(deadline: .now + .milliseconds(100))
        let preview = try environment.parse("<h1>{{ post.title }}</h1>", name: "preview")
        let html = try preview.render(["post": ["title": "Draft"]], options: options)
        #expect(html == "<h1>Draft</h1>")
    }

    @Test func standardFiltersAreDefined() {
        #expect((try? Environment().parse("{{ post.title | upcase }}")) != nil)
        let error = thrownLiquidError { try Environment().parse("{{ post.title | shout }}") }
        #expect(error?.kind == .undefinedFilter)
        #expect(Environment().filters.count == 61)
    }

    @Test func filters() throws {
        let date = Environment().filters["date"]
        let context = FilterContext(now: 1_700_000_000, utcOffset: 3600)
        let stamp = try date?.function("now", FilterArguments(positional: ["%b %-d, %Y %H:%M"]), context)
        #expect(stamp == "Nov 14, 2023 23:13")
        // "Nov 14, 2023 23:13"
    }

    @Test func renderingUntrustedTemplates() {
        var limits = LiquidLimits.default
        limits.maxSourceBytes = 256 * 1024
        limits.maxLoopIterations = 100_000
        limits.maxOutputBytes = 2 * 1024 * 1024
        limits.maxRenderDuration = .milliseconds(200)

        let environment = Environment(limits: limits)
        #expect(environment.limits.maxSourceBytes == 262_144)
        #expect(environment.limits.maxParseDepth == 100)
    }

    @Test func limitsTableMatchesTheDefaults() {
        let limits = LiquidLimits.default
        #expect(limits.maxSourceBytes == 1024 * 1024)
        #expect(limits.maxParseDepth == 100)
        #expect(LiquidLimits.maxSafeParseDepth == 128)
        #expect(limits.maxPartialDepth == 32)
        #expect(limits.maxLoopIterations == 1_000_000)
        #expect(limits.maxRenderScore == 10_000_000)
        #expect(limits.maxOutputBytes == 8 * 1024 * 1024)
        #expect(limits.maxAssignBytes == 8 * 1024 * 1024)
        #expect(limits.maxRenderDuration == .seconds(5))
        #expect(LimitKind.allCases.count == 8)
    }

    @Test func errorsAndLocations() throws {
        do {
            _ = try Environment().parse("{% if post.draft %}Draft{% endunless %}", name: "post")
            Issue.record("expected a syntax error")
        } catch let error as LiquidError {
            print(error)
            #expect(
                "\(error)"
                    == "Liquid syntax error (post:1:25): 'endunless' is not a valid delimiter for if tags. use endif")
            #expect(error.kind == .syntax)
            // Liquid syntax error (post:1:25): 'endunless' is not a valid delimiter for if tags. use endif
        }
    }

    @Test func syntaxModes() throws {
        let environment = Environment(syntax: .warn)
        let template = try environment.parse("{{ post.title post.author }}", name: "post")
        #expect(template.warnings.count == 1)

        for warning in template.warnings {
            print(warning)
            #expect("\(warning)" == "Liquid syntax error (post:1:15): Expected the end of the markup but found 'post'")
            // Liquid syntax error (post:1:15): Expected the end of the markup but found 'post'
        }
    }

    @Test func dataFromLiterals() {
        let globals: [String: LiquidValue] = [
            "post": [
                "title": "Parsing Liquid in Swift",
                "tags": ["swift", "liquid"],
                "word_count": 1_200,
                "draft": false,
            ]
        ]
        #expect(
            globals["post"]
                == .object([
                    "title": "Parsing Liquid in Swift", "tags": .array(["swift", "liquid"]), "word_count": .int(1200),
                    "draft": .bool(false),
                ]))
    }

    @Test func dataFromJSON() throws {
        let document = try LiquidValue(json: #"{"post": {"title": "Hello", "tags": ["swift", "liquid"]}}"#)
        var globals: [String: LiquidValue] = [:]
        if case .object(let variables) = document {
            for (name, value) in variables {
                globals[name] = value
            }
        }
        let html = try Environment().parse("{{ post.title }}: {{ post.tags | join: ', ' }}").render(globals)
        // html == "Hello: swift, liquid"
        #expect(html == "Hello: swift, liquid")
        #expect(globals["post"] == ["title": "Hello", "tags": ["swift", "liquid"]])
    }

    @Test func extending() throws {
        let excerpt = Filter(name: "excerpt") { input, _ in
            guard case .string(let text) = input else {
                return input
            }
            return .string(text.split(separator: " ").prefix(20).joined(separator: " "))
        }

        let environment = Environment(filters: [excerpt])
        let template = try environment.parse("<p>{{ post.body | excerpt }}</p>", name: "post")
        let html = try template.render(["post": ["body": "A short body"]])
        // <p>A short body</p>
        #expect(html == "<p>A short body</p>")
        #expect(template.warnings.isEmpty)
        let long = LiquidValue.string((1...30).map(String.init).joined(separator: " "))
        #expect(
            try excerpt.function(long, FilterArguments(), FilterContext())
                == .string((1...20).map(String.init).joined(separator: " ")))
        #expect(try excerpt.function(7, FilterArguments(), FilterContext()) == 7)
    }

    @Test func compatibility() {
        let environment = Environment(syntax: .lax, outputEscaping: .none)
        #expect(environment.syntax == .lax)
        #expect(environment.outputEscaping == .none)
        #expect(Environment().syntax == .strict)
        #expect(Environment().outputEscaping == .html)
    }
}
