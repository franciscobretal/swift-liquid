/// Templates that look like real use, shared by the end-to-end suites.
enum Fixtures {
    static let blogLayout = """
        {%- # The blog index: a header partial, a list of articles, a footer. -%}
        {% render 'header', title: blog.title, show_search: true %}
        {%- assign featured = articles | default: blog.articles -%}
        {%- capture heading -%}
          {{ blog.title | upcase }} ({{ articles.size }})
        {%- endcapture -%}
        <h1>{{ heading }}</h1>
        {% for article in featured limit: settings.per_page offset: continue %}
          <article class="{% cycle 'odd', 'even' %}">
            <h2>{{ article.title | escape }}</h2>
            {% if article.published_at and article.author %}
              <p>By {{ article.author.name }} on {{ article.published_at | date: format: 'month_day_year' }}</p>
            {% elsif article.draft %}
              <p>Draft</p>
            {% else %}
              <p>Unpublished</p>
            {% endif %}
            {% case article.kind %}
              {% when 'video' %}{% render 'video', src: article.media[0].src %}
              {% when 'gallery', 'album' %}{% render 'gallery' for article.images as image %}
              {% else %}{{ article.excerpt | truncate: 120 }}
            {% endcase %}
            {% unless article.tags == empty %}
              <ul>{% for tag in article.tags reversed %}<li>{{ tag }}</li>{% endfor %}</ul>
            {% endunless %}
          </article>
        {% else %}
          <p>No articles yet.</p>
        {% endfor %}
        {% liquid
          assign year = 'now' | date: '%Y'
          echo year | append: ' · ' | append: blog.title
        %}
        {% raw %}{{ shown verbatim }}{% endraw %}
        {% comment %}A {{ broken }} output and an {% unknown %} tag are ignored.{% endcomment %}
        """

    static let docsIndex = """
        {% tablerow page in section.pages cols: 3 limit: 12 %}
          {% ifchanged %}<h3>{{ page.chapter }}</h3>{% endifchanged %}
          {% increment shown %}{{ page.title }} — {{ page.word_count | plus: 0 }} words
          {% if page.draft == true or page.revision <= 0 %}{% continue %}{% endif %}
          {% for heading in page.headings %}{% if forloop.index > 3 %}{% break %}{% endif %}{{ heading.text }}{% endfor %}
        {% endtablerow %}
        {% include 'pagination' with section.paginate as pager %}
        {% decrement remaining %}
        """

    static let blogJSON = """
        {
          "blog": {"title": "Notes", "articles": [
            {"title": "First", "kind": "text", "tags": ["a", "b"], "published_at": "2026-01-02",
             "author": {"name": "Ada"}, "excerpt": "Hello"},
            {"title": "Second", "kind": "video", "media": [{"src": "v.mp4"}], "draft": true, "tags": []}
          ]},
          "settings": {"per_page": 10, "ratio": 1.5, "large": 12345678901234567890}
        }
        """
}
