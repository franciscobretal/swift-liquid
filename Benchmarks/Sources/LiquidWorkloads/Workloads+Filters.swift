extension Workloads {
    /// String filters chained over every product's title, vendor and handle.
    public static let stringFilters = Workload(
        name: "filters-string",
        summary: "Chains of string filters (case, replace, truncate, split, slice, append) over 1,000 products",
        source: """
            {%- for product in collection.products %}
            {{ product.title | downcase | capitalize | replace: "e", "3" | truncate: 24 | append: "…" }}
            {{ product.vendor | upcase | prepend: "by " | remove: "&" | strip | truncatewords: 2 }}
            {{ product.handle | split: "-" | first | size }} {{ product.title | slice: 0, 6 | split: "" | reverse | join: "" | default: "x" }}
            {{ product.title | replace_first: " ", "_" | lstrip | rstrip | url_encode }}
            {%- endfor %}
            """)

    /// Integer and float arithmetic, including `divided_by` with both kinds of divisor.
    public static let mathFilters = Workload(
        name: "filters-math",
        summary:
            "Integer and float arithmetic (plus, times, divided_by, modulo, round, ceil, floor) over 1,000 products",
        source: """
            {%- for product in collection.products %}
            {{ product.price | divided_by: 100.0 | round: 2 }} {{ product.price | divided_by: 3 }} {{ product.price | times: 1.2 | floor }}
            {{ product.price | plus: 499 | minus: 99 | modulo: 7 }} {{ product.weight | ceil | abs | at_least: 1 | at_most: 500 }}
            {{ product.weight | times: 2.5 | divided_by: 3 | round }} {{ forloop.index | times: product.variants.size | plus: 1 }}
            {%- endfor %}
            """)

    /// Date parsing and formatting from strings and Unix timestamps.
    public static let dateFilters = Workload(
        name: "filters-date",
        summary: "date with several strftime formats, from date strings and Unix timestamps, over 1,000 products",
        source: """
            {%- for product in collection.products %}
            {{ product.created_at | date: "%Y-%m-%d" }} {{ product.created_at | date: "%a, %d %b %Y %H:%M:%S" }}
            {{ product.updated_at | date: settings.date_format }} {{ product.updated_at | date: "%B %e, %Y at %l:%M %p" }}
            {%- endfor %}
            """)

    /// HTML-producing and HTML-reading filters over every product's description.
    public static let htmlFilters = Workload(
        name: "filters-html",
        summary: "escape, escape_once, strip_html, newline_to_br and url_encode over 1,000 product descriptions",
        source: """
            {%- for product in collection.products %}
            {{ product.description | escape }}
            {{ product.title | escape_once }} {{ product.description | strip_html | truncate: 60 }}
            {{ product.description | newline_to_br }} {{ product.title | url_encode }}
            {%- endfor %}
            """)

    /// Array filters over every product's tags and variants.
    public static let arrayFilters = Workload(
        name: "filters-array",
        summary: "join, sort, uniq, map, where, first/last and concat over 1,000 products' tags and variants",
        source: """
            {%- for product in collection.products %}
            {{ product.tags | join: ", " }} {{ product.tags | sort | uniq | join: "/" }}
            {{ product.variants | map: "title" | join: " | " }} {{ product.variants | where: "available" | size }}
            {{ product.variants | map: "price" | sort | last }} {{ product.tags | concat: product.tags | uniq | size }}
            {%- endfor %}
            """)
}
