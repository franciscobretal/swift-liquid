import Foundation
import Liquid
import Testing

/// Templates that lean on the standard filters, rendered through the public API only on data decoded from JSON, as
/// a host would load it.
@Suite("Filters end to end")
struct FiltersEndToEndTests {
    private static let catalog = """
        {
          "collection": {
            "title": "Winter <Sale>",
            "products": [
              {"title": "Wool hat", "price": 1999, "tags": ["wool", "warm"], "available": true,
               "published_at": "2024-01-15T09:30:00Z", "vendor": "North"},
              {"title": "Scarf & gloves", "price": 2450.5, "tags": ["wool"], "available": false,
               "published_at": "2024-02-01T18:00:00Z", "vendor": "South"},
              {"title": "Boots", "price": "89.90", "tags": [], "available": true,
               "published_at": "2023-12-24T08:00:00Z", "vendor": "North"}
            ]
          },
          "user": {"name": "<script>alert('x')</script>", "bio": "Likes \\"quotes\\" & <b>bold</b>\\nand lines"}
        }
        """

    private func globals() throws -> [String: LiquidValue] {
        try JSONDecoder().decode([String: LiquidValue].self, from: Data(Self.catalog.utf8))
    }

    @Test func aCollectionPageBuiltWithFilters() throws {
        let source = """
            {%- assign available = collection.products | where: "available" -%}
            {%- assign vendors = collection.products | map: "vendor" | uniq | sort -%}
            {%- assign by_date = collection.products | sort: "published_at" -%}
            <h1>{{ collection.title | upcase }}</h1>
            <p>{{ available | size }} of {{ collection.products | size }} available from {{ vendors | join: ", " }}</p>
            {% for product in by_date -%}
            <li>{{ product.title | truncate: 10 }}: {{ product.price | divided_by: 100.0 | round: 2 }} \
            ({{ product.published_at | date: "%b %-d, %Y" }}){% if product.tags.size > 0 %} \
            [{{ product.tags | join: "/" }}]{% endif %}</li>
            {% endfor -%}
            Total: {{ collection.products | sum: "price" | divided_by: 100 | round: 2 }}
            """
        let output = try Environment().parse(source).render(globals())
        #expect(
            output == """
                <h1>WINTER &lt;SALE&gt;</h1>
                <p>2 of 3 available from North, South</p>
                <li>Boots: 0.9 (Dec 24, 2023)</li>
                <li>Wool hat: 19.99 (Jan 15, 2024) [wool/warm]</li>
                <li>Scarf &amp;...: 24.51 (Feb 1, 2024) [wool]</li>
                Total: 45.39
                """)
    }

    @Test func hostileStringsStayEscapedThroughFilterChains() throws {
        let source = """
            {{ user.name | append: "!" | upcase }}
            {{ user.bio | newline_to_br }}
            {{ user.bio | strip_html | escape }}
            {{ user.name | split: "" | reverse | join }}
            {% capture card %}<b>{{ user.name }}</b>{% endcapture %}{{ card | append: user.name | strip }}
            {{ user.name | url_encode }}
            """
        let output = try Environment().parse(source).render(globals())
        #expect(!output.contains("<script"))
        #expect(!output.contains("<SCRIPT"))
        #expect(!output.contains("<b>bold"))
        #expect(output.contains("&lt;SCRIPT&gt;ALERT(&#39;X&#39;)&lt;/SCRIPT&gt;!"))
        #expect(output.contains("Likes &quot;quotes&quot; &amp; &lt;b&gt;bold&lt;/b&gt;<br />\nand lines"))
        #expect(output.contains("Likes &quot;quotes&quot; &amp; bold\nand lines"))
        #expect(output.contains("&gt; t p i r c s / &lt; ) &#39; x &#39; ("))
        #expect(output.contains("<b>&lt;script&gt;alert(&#39;x&#39;)&lt;/script&gt;</b>&lt;script&gt;"))
        #expect(output.contains("%3Cscript%3Ealert%28%27x%27%29%3C%2Fscript%3E"))
    }

    @Test func aFilterThatWouldPassTheLimitFailsTheRender() throws {
        let environment = Environment(limits: LiquidLimits(maxAssignBytes: 1 << 12, maxRenderDuration: nil))
        let template = try environment.parse(
            "{% assign s = 'ab' %}{% for i in (1..20) %}{% assign s = s | append: s %}{% endfor %}{{ s.size }}")
        #expect {
            try template.render()
        } throws: { error in
            (error as? LiquidError)?.kind == .limitExceeded(.assignBytes)
        }
        let replace = try environment.parse("{{ user.name | replace: '<', '&lt;&lt;&lt;&lt;' | size }}")
        #expect(try replace.render(globals()) == "57")
        let huge = try environment.parse("{{ 'x' | append: big | replace: 'x', big }}")
        #expect {
            try huge.render(["big": .string(String(repeating: "x", count: 1 << 11))])
        } throws: { error in
            (error as? LiquidError)?.kind == .limitExceeded(.assignBytes)
                && (error as? LiquidError)?.message.contains("replace") == true
        }
    }
}
