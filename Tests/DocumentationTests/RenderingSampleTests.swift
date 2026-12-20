import Liquid
import Testing

/// The samples of the Rendering, Partials and Escaping articles, in the order they appear there.
@Suite("Rendering article samples")
struct RenderingSampleTests {
    @Test func rendering() throws {
        let environment = Environment()
        let template = try environment.parse(
            "{% for product in collection.products %}<li>{{ product.title }}</li>{% endfor %}",
            name: "collection"
        )
        let html = try template.render([
            "collection": ["products": [["title": "Mug"], ["title": "Poster"]]]
        ])
        // html == "<li>Mug</li><li>Poster</li>"
        #expect(html == "<li>Mug</li><li>Poster</li>")

        do {
            let environment = Environment()
            let template = try environment.parse(
                "{% for name in page.sections %}<h2>{{ self[name].title }}</h2>{% endfor %}",
                name: "page"
            )
            let html = try template.render([
                "page": ["sections": ["intro", "contact"]],
                "intro": ["title": "Welcome"],
                "contact": ["title": "Write to us"],
            ])
            // html == "<h2>Welcome</h2><h2>Write to us</h2>"
            #expect(html == "<h2>Welcome</h2><h2>Write to us</h2>")
        }

        let strict = Environment(undefined: .strict)
        let page = try strict.parse("<h1>{{ page.title }}</h1>", name: "page")

        do {
            _ = try page.render(["page": ["heading": "Welcome"]])
            Issue.record("expected an undefined variable")
        } catch let error as LiquidError where error.kind == .undefinedVariable {
            print(error)
            #expect("\(error)" == "Liquid undefined variable error (page:1:5): undefined variable page.title")
            // Liquid undefined variable error (page:1:5): undefined variable page.title
        }

        let options = RenderOptions(
            limits: LiquidLimits(maxOutputBytes: 64 * 1024),
            deadline: .now + .milliseconds(250),
            now: 1_767_225_600,
            utcOffset: 3_600
        )
        let output = try template.render(["collection": ["products": []]], options: options)
        #expect(output.isEmpty)

        var buffer = OutputBuffer(reservingCapacity: 4_096)
        let item = try environment.parse("<li>{{ article.title }}</li>", name: "item")
        for title in ["Release notes", "Roadmap"] {
            try item.render(["article": ["title": .string(title)]], into: &buffer)
        }
        // buffer.text == "<li>Release notes</li><li>Roadmap</li>"
        // buffer.byteCount == 38
        #expect(buffer.text == "<li>Release notes</li><li>Roadmap</li>")
        #expect(buffer.byteCount == 38)
    }

    @Test func partials() throws {
        struct PartialFiles: PartialSource {
            let files: [String: String]

            func partial(named name: String) throws -> PartialContent? {
                guard !name.contains(".."), !name.hasPrefix("/") else { return nil }
                return files["partials/\(name)"].map(PartialContent.source)
            }
        }

        let partials = PartialFiles(files: [
            "partials/price": "<span class=\"price\">{{ amount }} {{ currency }}</span>"
        ])
        #expect(try partials.partial(named: "../partials/price") == nil)
        #expect(try partials.partial(named: "/partials/price") == nil)
        let environment = Environment(partials: partials)
        let template = try environment.parse(
            "{{ product.title }}: {% render 'price', amount: product.price, currency: 'EUR' %}")
        let html = try template.render(["product": ["title": "Mug", "price": 12]])
        // html == "Mug: <span class=\"price\">12 EUR</span>"
        #expect(html == "Mug: <span class=\"price\">12 EUR</span>")

        let renderOnly = Environment(partials: partials, allowsInclude: false)
        let legacy = try renderOnly.parse("{% include 'price' %}")

        do {
            _ = try legacy.render()
            Issue.record("expected include to be disallowed")
        } catch let error as LiquidError {
            print(error.message)
            #expect(error.message == "include usage is not allowed in this context")
            // include usage is not allowed in this context
        }

        final class PartialTimer: RenderObserver, @unchecked Sendable {
            private var started: [ContinuousClock.Instant] = []
            private(set) var calls: [String: Int] = [:]
            private(set) var time: [String: Duration] = [:]

            func willRenderPartial(named name: String) {
                started.append(.now)
            }

            func didRenderPartial(named name: String) {
                guard let start = started.popLast() else { return }
                calls[name, default: 0] += 1
                time[name, default: .zero] += .now - start
            }
        }

        let timer = PartialTimer()
        let list = try environment.parse("{% render 'price' for amounts as amount %}", name: "list")
        _ = try list.render(["amounts": [3, 5, 8]], options: RenderOptions(observer: timer))
        // timer.calls == ["price": 3]
        #expect(timer.calls == ["price": 3])
        #expect(timer.time.keys.sorted() == ["price"])
    }

    @Test func escaping() throws {
        let environment = Environment()
        let template = try environment.parse("<p class=\"comment\">{{ comment.body }}</p>")
        let html = try template.render(["comment": ["body": "<script>alert('hi')</script>"]])
        // html == "<p class=\"comment\">&lt;script&gt;alert(&#39;hi&#39;)&lt;/script&gt;</p>"
        #expect(html == "<p class=\"comment\">&lt;script&gt;alert(&#39;hi&#39;)&lt;/script&gt;</p>")

        let globals: [String: LiquidValue] = [
            "article": ["body": .safe("<p>Sanitized <em>HTML</em></p>")]
        ]
        let body = try environment.parse("{{ article.body }}").render(globals)
        // body == "<p>Sanitized <em>HTML</em></p>"
        #expect(body == "<p>Sanitized <em>HTML</em></p>")

        let plainText = Environment(outputEscaping: .none)
        let line = try plainText.parse("Order for {{ user.name }}").render(["user": ["name": "Ana & Luis"]])
        // line == "Order for Ana & Luis"
        #expect(line == "Order for Ana & Luis")
    }
}
