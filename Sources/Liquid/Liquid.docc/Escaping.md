# Escaping

Keep text written by other people from becoming markup in your pages.

## Overview

With ``OutputEscaping/html``, the default, everything a template writes from a value is HTML-escaped: `{{ }}` output, `echo` and `cycle`. The five characters that can change the meaning of HTML become entities:

| Character | Written as |
|---|---|
| `&` | `&amp;` |
| `<` | `&lt;` |
| `>` | `&gt;` |
| `"` | `&quot;` |
| `'` | `&#39;` |

The template's own text, and the contents of `raw`, are written as they are: the template's author decides its markup, the data does not.

```swift
let environment = Environment()
let template = try environment.parse("<p class=\"comment\">{{ comment.body }}</p>")
let html = try template.render(["comment": ["body": "<script>alert('hi')</script>"]])
// html == "<p class=\"comment\">&lt;script&gt;alert(&#39;hi&#39;)&lt;/script&gt;</p>"
```

### HTML you trust

A value you have already sanitized, or built yourself, is written as is when you mark it ``LiquidValue/safe(_:)``. A filter that returns markup marks its result the same way:

```swift
let globals: [String: LiquidValue] = [
    "article": ["body": .safe("<p>Sanitized <em>HTML</em></p>")]
]
let body = try environment.parse("{{ article.body }}").render(globals)
// body == "<p>Sanitized <em>HTML</em></p>"
```

A safe string stays safe when it is passed around in variables, but text built from it by a filter is a new value, and is escaped unless the filter returns it safe. `capture` stores what its body wrote, whose values are already escaped, as safe text, so writing it again does not escape it twice. The standard filters never let plain text out unescaped and never escape safe HTML twice: `append`, `prepend`, `join` and `newline_to_br` escape the plain text they join to safe HTML, and filters that could rewrite markup return plain text. <doc:Filters> gives the rule filter by filter.

### Writing exactly what Shopify writes

Shopify Liquid never escapes output. Use ``OutputEscaping/none`` for templates written for Shopify that escape with the `escape` filter themselves, or for output that is not HTML, such as plain-text email or JSON:

```swift
let plainText = Environment(outputEscaping: .none)
let line = try plainText.parse("Order for {{ user.name }}").render(["user": ["name": "Ana & Luis"]])
// line == "Order for Ana & Luis"
```

Escaped bytes count against ``LiquidLimits/maxOutputBytes``: a value full of `<` takes four times its length.

## Topics

- ``OutputEscaping``
- ``LiquidValue/safe(_:)``
