import Liquid

/// A small theme: a layout, the partials it renders, and the data a host would decode from JSON.
enum RenderFixtures {
    static let layout = """
        {%- render 'header', title: blog.title, show_search: settings.search -%}
        <main>
        {%- for article in blog.articles limit: settings.per_page %}
          <article class="{% cycle 'odd', 'even' %}">
            <h2>{{ article.title }}</h2>
            {%- if article.author %}
            <p>By {{ article.author.name | initials }}</p>
            {%- elsif article.draft %}
            <p>Draft</p>
            {%- endif %}
            {%- case article.kind %}
              {%- when 'video' %}{% render 'video', src: article.media[0].src %}
              {%- when 'gallery' %}{% render 'image' for article.images as image %}
            {%- endcase %}
            {%- unless article.tags == empty %}
            <ul>{% for tag in article.tags %}<li>{{ forloop.index }}. {{ tag }}</li>{% endfor %}</ul>
            {%- endunless %}
          </article>
        {%- else %}
          <p>No articles yet.</p>
        {%- endfor %}
        </main>
        {% render 'footer' with blog as site %}
        """

    static let partials: [String: String] = [
        "header": "<header><h1>{{ title }}</h1>{% if show_search %}<form>search</form>{% endif %}</header>",
        "video": "<video src=\"{{ src }}\"></video>",
        "image": "<img src=\"{{ image.src }}\" alt=\"{{ forloop.index }}/{{ forloop.length }}\">",
        "footer": "<footer>{{ site.title }} · {{ site.articles.size }} articles</footer>",
    ]

    static let json = """
        {
          "settings": {"per_page": 3, "search": true},
          "blog": {
            "title": "Notes & Essays",
            "articles": [
              {"title": "First", "kind": "text", "author": {"name": "Ada Lovelace"}, "tags": ["math", "engines"]},
              {"title": "Second", "kind": "video", "draft": true, "media": [{"src": "talk.mp4"}], "tags": []},
              {"title": "Third", "kind": "gallery", "images": [{"src": "a.png"}, {"src": "b.png"}], "tags": []}
            ]
          }
        }
        """

    static let expected = """
        <header><h1>Notes &amp; Essays</h1><form>search</form></header><main>
          <article class="odd">
            <h2>First</h2>
            <p>By AL</p>
            <ul><li>1. math</li><li>2. engines</li></ul>
          </article>
          <article class="even">
            <h2>Second</h2>
            <p>Draft</p><video src="talk.mp4"></video>
          </article>
          <article class="odd">
            <h2>Third</h2><img src="a.png" alt="1/2"><img src="b.png" alt="2/2">
          </article>
        </main>
        <footer>Notes &amp; Essays · 3 articles</footer>
        """

    struct Partials: PartialSource {
        let sources: [String: String]

        func partial(named name: String) throws -> PartialContent? {
            sources[name].map(PartialContent.source)
        }
    }

    /// The host's own filter: the initials of a name.
    static let initials = Filter(name: "initials") { input, _ in
        guard case .string(let name) = input else {
            return input
        }
        return .string(String(name.split(separator: " ").compactMap(\.first)))
    }
}
