extension Workloads {
    /// A large template, about 230 KB, built from 160 sections that each use most of the language: conditions,
    /// `case`, loops with `limit` and `offset`, `assign`, `capture`, `cycle`, comments, `raw` and filter chains.
    /// Only parsing is measured.
    public static let largeTemplate = Workload(
        name: "large-template",
        summary: "A 230 KB template of 160 varied sections using most tags and filters; parse only",
        source: (1...160).map(largeTemplateSection).joined(separator: "\n"),
        rendersToo: false)

    private static func largeTemplateSection(_ number: Int) -> String {
        """
        {%- comment %} Section \(number): a block of the page builder. {% endcomment %}
        <section id="section-\(number)" class="{% cycle 'odd', 'even' %}">
          {%- assign heading_\(number) = page.title | append: " \(number)" | escape %}
          {%- capture subtitle_\(number) %}{{ collection.title | upcase }} / {{ \(number) | times: 3 | plus: 1 }}{% endcapture %}
          <h2>{{ heading_\(number) }}</h2><p>{{ subtitle_\(number) | strip }}</p>
          {%- if user and user.name != blank %}
            <p>Hello {{ user.name | split: " " | first }}</p>
          {%- elsif page.title contains "Sale" or \(number) > 80 %}
            <p>{{ "Welcome" | prepend: "~ " }}</p>
          {%- else %}
            <p>{{ settings.theme.colors.palette.primary.shades.dark.name | default: "none" }}</p>
          {%- endif %}
          {%- assign remainder_\(number) = \(number) | modulo: 4 %}
          {%- case remainder_\(number) %}
            {%- when 0 %}<span>zero</span>
            {%- when 1, 2 %}<span>low</span>
            {%- else %}<span>high</span>
          {%- endcase %}
          <ul>
          {%- for product in collection.products limit: 3 offset: \(number % 50) %}
            <li>{{ forloop.index }}: {{ product.title | truncate: 20 }} — {{ product.price | divided_by: 100.0 | round: 2 }}
            {%- unless product.available %} (sold out){% endunless %}</li>
          {%- else %}
            <li>Nothing here</li>
          {%- endfor %}
          </ul>
          {%- raw %}<code>{{ not parsed \(number) }}</code>{% endraw %}
          {%- for i in (1..3) reversed %}{% if i == 2 %}{% continue %}{% endif %}<b>{{ i }}</b>{% endfor %}
          <p data-tags="{{ collection.products.first.tags | sort | join: ',' }}">{{ article.excerpt | strip_html | truncatewords: 8 }}</p>
        </section>
        """
    }
}
