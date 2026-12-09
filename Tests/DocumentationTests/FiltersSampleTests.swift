import Liquid
import Testing

/// The samples of the Filters article.
@Suite("Filters samples")
struct FiltersSampleTests {
    @Test func renderingWithAMomentAndOffset() throws {
        let template = try Environment().parse("{{ article.title | upcase }}, {{ 'now' | date: '%b %-d' }}")
        let line = try template.render(
            ["article": ["title": "Spring"]], options: RenderOptions(now: 1_700_000_000, utcOffset: 3600))
        #expect(line == "SPRING, Nov 14")
        // "SPRING, Nov 14"
    }

    @Test func callingAStandardFilterAndReadingTheRendersMoment() throws {
        let environment = Environment()
        let date = environment.filters["date"]
        let published = try date?.function(
            "2016-03-14T10:15:00+01:00", FilterArguments(positional: ["%b %-d, %H:%M"]), FilterContext())
        #expect(published == "Mar 14, 10:15")
        // "Mar 14, 10:15"

        let context = FilterContext(now: 1_700_000_000, utcOffset: 3600)
        let today = try date?.function("now", FilterArguments(positional: ["%Y-%m-%d %H:%M"]), context)
        #expect(today == "2023-11-14 23:13")
        // "2023-11-14 23:13"
    }

    @Test func argumentCountErrorsCountTheInput() {
        let error = thrownLiquidError {
            try Environment().filters["append"]?.function("Hat", FilterArguments(), FilterContext())
        }
        #expect(error?.kind == .argument)
        #expect(error?.message == "wrong number of arguments (given 1, expected 2)")
    }

    @Test func liquidSnippetsParse() throws {
        let environment = Environment()
        for source in [
            "{{ product.title | upcase | truncate: 12 }}",
            "{{ article.content | strip_html | truncatewords: 30, \"…\" }}",
            "{% assign tags = article.tags_list | split: \", \" %}",
            "<a href=\"/search?q={{ page.title | url_encode }}\">{{ page.title | escape }}</a>",
            "{% assign available = collection.products | where: \"available\" %}",
            "{% assign by_price = available | sort: \"price\" %}",
            "{{ by_price | map: \"title\" | join: \", \" }}",
            "{{ product.price | times: 1.2 | round: 2 }}",
            "{{ cart.item_count | at_least: 1 }}",
            "{{ product.vendor | default: \"Unknown\" }}",
            "{{ user.subscribed | default: true, allow_false: true }}",
            "{{ article.published_at | date: \"%B %-d, %Y\" }}",
            "{{ \"now\" | date: \"%Y-%m-%d %H:%M\" }}",
            "{{ article.content | newline_to_br }}",
            "{% assign name = user.name | escape %}{{ captured | append: name }}",
        ] {
            _ = try environment.parse(source)
        }
    }
}
