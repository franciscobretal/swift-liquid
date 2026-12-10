/// Every workload, in the order they are reported.
public enum Workloads {
    /// All workloads.
    public static let all: [Workload] = [
        productListing, nestedLoops, outputHeavy, layoutWithPartials, deepLookups,
        stringFilters, mathFilters, dateFilters, htmlFilters, arrayFilters,
        largeTemplate,
    ]

    /// A collection page: 1,000 products with 3–5 variants each, conditions, `forloop`, a value read from outside
    /// the loop, and `escape`, `upcase`, `divided_by`, `round` and `join`.
    public static let productListing = Workload(
        name: "product-listing",
        summary: "A collection page: 1,000 products with variants, conditions, forloop and common filters",
        source: """
            <h1>{{ collection.title }}</h1>
            <ul class="products">
            {%- for product in collection.products %}
              <li class="product{% if forloop.first %} first{% endif %}{% unless product.available %} sold-out{% endunless %}" data-index="{{ forloop.index }}">
                <a href="/products/{{ product.handle }}">{{ product.title | escape }}</a>
                <span class="vendor">{{ product.vendor | upcase }}</span>
                <span class="price">{{ product.price | divided_by: 100.0 | round: 2 }} {{ settings.currency }}</span>
                {%- if product.compare_at_price and product.compare_at_price > product.price %}
                <s>{{ product.compare_at_price | divided_by: 100.0 | round: 2 }}</s>
                {%- endif %}
                <span class="tags">{{ product.tags | join: ", " }}</span>
                <ul class="variants">
                {%- for variant in product.variants %}
                  <li{% if variant.available == false %} class="unavailable"{% endif %}>{{ variant.title }}: {{ variant.price | divided_by: 100 }}</li>
                {%- endfor %}
                </ul>
              </li>
            {%- endfor %}
            </ul>
            """)

    /// Four nested loops of twelve, two over arrays and two over ranges, reading every loop variable and `forloop`.
    public static let nestedLoops = Workload(
        name: "nested-loops",
        summary: "Four nested loops of 12 (20,736 innermost iterations) reading every loop variable",
        source: """
            {%- for a in levels %}
            {%- for b in levels %}
            {%- for c in (1..12) %}
            {%- for d in (1..12) %}{{ a }}.{{ b }}.{{ c }}.{{ d }}{% if forloop.last %}|{{ forloop.index }}{% endif %} {% endfor %}
            {%- endfor %}
            {%- endfor %}
            {%- endfor %}
            """)

    /// A long page of text and output with HTML escaping on: 2,000 lines, each reading three values whose text
    /// needs escaping.
    public static let outputHeavy = Workload(
        name: "output-heavy",
        summary: "2,000 lines of markup, each with three outputs whose text needs HTML escaping",
        source: (1...2_000).map { line in
            "<p class=\"line-\(line)\">{{ page.title }} by {{ user.name }}: {{ article.excerpt }}</p>"
        }.joined(separator: "\n"))

    /// A layout that renders a header, 200 product cards and a footer from partials, with `render` arguments and
    /// `render … for`.
    public static let layoutWithPartials = Workload(
        name: "layout-partials",
        summary: "A layout rendering header, footer and 200 product-card partials with arguments",
        source: """
            <!doctype html>
            <html>
            <head><title>{{ page.title }}</title></head>
            <body>
            {% render 'header', menu: menu, user: user %}
            <main>
              <h1>{{ collection.title }}</h1>
              {%- for product in collection.products limit: 100 %}
              {% render 'product-card', product: product, currency: settings.currency, position: forloop.index %}
              {%- endfor %}
              {%- assign featured = collection.products | slice: 0, 100 %}
              {% render 'product-card' for featured as product, currency: settings.currency, position: 0 %}
            </main>
            {% render 'footer', page: page %}
            </body>
            </html>
            """,
        partials: [
            "header": """
            <header>
              <nav>{% for link in menu %}<a href="{{ link.url }}">{{ link.title }}</a>{% endfor %}</nav>
              {% if user %}<span class="user">Signed in as {{ user.name }}</span>{% endif %}
            </header>
            """,
            "product-card": """
            <article class="card" data-position="{{ position }}">
              <h2><a href="/products/{{ product.handle }}">{{ product.title }}</a></h2>
              <p class="price">{{ product.price | divided_by: 100.0 | round: 2 }} {{ currency }}</p>
              {%- if product.available %}<button>Add to cart</button>{% else %}<span>Sold out</span>{% endif %}
              <p>{{ product.description | strip_html | truncate: 80 }}</p>
            </article>
            """,
            "footer": """
            <footer><a href="{{ page.url }}">{{ page.title }}</a> &copy; 2026</footer>
            """,
        ])

    /// Long paths into nested objects and arrays: eight levels deep, indexed, by `first`, `size` and brackets.
    public static let deepLookups = Workload(
        name: "deep-lookups",
        summary: "Eight-level object paths, array indexes, first/size and bracket lookups, 1,000 times",
        source: """
            {%- for product in collection.products %}
            {{ settings.theme.colors.palette.primary.shades.dark.hex }} {{ product.variants.first.title }} {{ product.variants[1].price }} {{ product.variants.size }} {{ product["vendor"] }} {{ product.metadata.dimensions.box.outer.width }} {{ user.account.profile.address.city }} {{ collection.products[0].variants.last.options.color }}
            {%- endfor %}
            """)
}
