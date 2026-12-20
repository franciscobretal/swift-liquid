import Liquid
import Testing

/// The samples in the `///` comments of public symbols.
@Suite("Symbol documentation samples")
struct SymbolDocumentationSampleTests {
    @Test func environment() throws {
        let environment = Environment(limits: LiquidLimits(maxSourceBytes: 64 * 1024), syntax: .warn)
        let template = try environment.parse("{{ page.title }}", name: "docs/title")
        let html = try template.render(["page": ["title": "Limits"]])
        #expect(html == "Limits")
        #expect(template.name == "docs/title")
        #expect(environment.syntax == .warn)
    }

    @Test func readingJSONBytes() throws {
        let product = try LiquidValue(json: Array(#"{"title": "Shirt", "sizes": ["S", "M"]}"#.utf8))
        #expect(product == ["title": "Shirt", "sizes": ["S", "M"]])
    }

    @Test func readingJSONText() throws {
        let article = try LiquidValue(json: #"{"title": "Hello", "tags": ["news", "swift"]}"#)
        guard case .object(let object) = article else {
            Issue.record("expected an object")
            return
        }
        #expect(object.keys == ["title", "tags"])
    }

    @Test func renderObserver() throws {
        struct InMemoryPartials: PartialSource {
            let sources: [String: String]

            func partial(named name: String) throws -> PartialContent? {
                sources[name].map(PartialContent.source)
            }
        }

        final class PartialLog: RenderObserver, @unchecked Sendable {
            private(set) var events: [String] = []

            func willRenderPartial(named name: String) {
                events.append("enter \(name)")
            }

            func didRenderPartial(named name: String) {
                events.append("leave \(name)")
            }
        }

        let environment = Environment(partials: InMemoryPartials(sources: ["card": "<li>card</li>"]))
        let log = PartialLog()
        let template = try environment.parse("{% render 'card' %}{% render 'card' %}", name: "page")
        _ = try template.render([:], options: RenderOptions(observer: log))
        // log.events == ["enter card", "leave card", "enter card", "leave card"]
        #expect(log.events == ["enter card", "leave card", "enter card", "leave card"])
    }

    @Test func template() throws {
        let template = try Environment().parse("<h1>{{ page.title }}</h1>", name: "page")
        let html = try template.render(["page": ["title": "Installation"]])
        // html == "<h1>Installation</h1>"
        #expect(html == "<h1>Installation</h1>")
    }

    @Test func outputBuffer() throws {
        var buffer = OutputBuffer()
        let template = try Environment().parse("<li>{{ page.title }}</li>")
        for page in ["Home", "About"] {
            try template.render(["page": ["title": .string(page)]], into: &buffer)
        }
        // buffer.text == "<li>Home</li><li>About</li>"
        #expect(buffer.text == "<li>Home</li><li>About</li>")
    }

    @Test func renderOptions() throws {
        let template = try Environment().parse("{{ page.title }}")
        let page: LiquidValue = ["title": "Options"]
        let options = RenderOptions(
            limits: LiquidLimits(maxOutputBytes: 64 * 1024),
            deadline: .now + .milliseconds(250),
            now: 1_767_225_600,
            utcOffset: 3_600
        )
        let html = try template.render(["page": page], options: options)
        #expect(html == "Options")
        #expect(options.now == 1_767_225_600)
    }

    @Test func partialSource() throws {
        struct InMemoryPartials: PartialSource {
            let sources: [String: String]

            func partial(named name: String) throws -> PartialContent? {
                sources[name].map(PartialContent.source)
            }
        }

        let environment = Environment(partials: InMemoryPartials(sources: ["price": "{{ amount }} {{ currency }}"]))
        let template = try environment.parse("{% render 'price', amount: 12, currency: 'EUR' %}")
        // try template.render() == "12 EUR"
        #expect(try template.render() == "12 EUR")
    }

    @Test func filter() throws {
        let initials = Filter(name: "initials") { input, _ in
            guard case .string(let name) = input else {
                return input
            }
            return .string(String(name.split(separator: " ").compactMap(\.first)))
        }
        let environment = Environment(filters: [initials])
        #expect(environment.filters["initials"] != nil)
        #expect(try initials.function("Ada King Lovelace", FilterArguments(), FilterContext()) == "AKL")
    }

    @Test func filterWithContext() throws {
        let secondsAgo = Filter(name: "seconds_ago") { input, _, context in
            guard case .int(let timestamp) = input else {
                return input
            }
            return .double(context.now - Double(timestamp))
        }
        let context = FilterContext(now: 1_700_000_000)
        #expect(try secondsAgo.function(1_699_999_940, FilterArguments(), context) == 60.0)
        #expect(try secondsAgo.function("soon", FilterArguments(), context) == "soon")
    }

    @Test func filterContext() throws {
        let shout = Filter(name: "shout") { input, _ in input }
        let context = FilterContext(now: 1_700_000_000)
        let shouted = try shout.function("hello", FilterArguments(), context)
        #expect(shouted == "hello")
        #expect(context.now == 1_700_000_000)
        #expect(context.limits == .default)
        #expect(context.utcOffset == 0)
    }

    @Test func liquidValue() {
        let page: LiquidValue = ["title": "Installation", "tags": ["setup", "swift"], "word_count": 640]
        #expect(page.isTruthy)
        guard case .object(let object) = page else {
            Issue.record("expected an object")
            return
        }
        #expect(object.keys == ["title", "tags", "word_count"])
    }
}
