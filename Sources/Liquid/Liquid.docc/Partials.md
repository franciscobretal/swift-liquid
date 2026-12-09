# Partials

Split templates into reusable pieces with `render` and `include`, and tell the environment where to find them.

## Overview

A partial is a template that another template renders by name. The environment's ``PartialSource`` turns a name into source text, or into a template you already parsed:

```swift
struct ThemePartials: PartialSource {
    let files: [String: String]

    func partial(named name: String) throws -> PartialContent? {
        files["snippets/\(name).liquid"].map(PartialContent.source)
    }
}

let partials = ThemePartials(files: [
    "snippets/price.liquid": "<span class=\"price\">{{ amount }} {{ currency }}</span>"
])
let environment = Environment(partials: partials)
let template = try environment.parse(
    "{{ product.title }}: {% render 'price', amount: product.price, currency: 'EUR' %}")
let html = try template.render(["product": ["title": "Mug", "price": 12]])
// html == "Mug: <span class=\"price\">12 EUR</span>"
```

Return `nil` for a name you do not have: the render fails with ``LiquidError/Kind/render``, located at the tag. Throw to fail the render with your own error. The source is asked each time a tag runs, so a source that serves many renders should cache parsed templates and return ``PartialContent/template(_:)``, which skips parsing. A partial given as source is parsed with the rendering environment, and its errors name the partial.

### render

`render` gives the partial a scope of its own. It sees the globals and the arguments the tag passes, and nothing the caller assigned; what it assigns stays inside it, and its `increment` counters start again from 0.

| Form | The partial sees |
|---|---|
| `{% render 'card', title: product.title %}` | `title` |
| `{% render 'card' with product %}` | `card`, the value of `product` |
| `{% render 'card' with product as item %}` | `item` |
| `{% render 'card' for products as item %}` | `item` and `forloop`, once per element |

A `break` or `continue` inside the partial ends only the partial. A partial rendered by `render` cannot use `include`.

### include

`include` renders the partial in the caller's scope, as if its text were pasted in: it reads and changes the caller's variables and counters, and a `break` inside it ends the caller's loop. Its name may be a variable, and with `with` or `for` and an array, it renders once per element.

`include` is deprecated in Shopify Liquid, and sharing a scope makes partials harder to reason about. Disallow it with `allowsInclude`; a template that uses it then fails when it renders:

```swift
let renderOnly = Environment(partials: partials, allowsInclude: false)
let legacy = try renderOnly.parse("{% include 'price' %}")

do {
    _ = try legacy.render()
} catch let error as LiquidError {
    print(error.message)
    // include usage is not allowed in this context
}
```

### Depth and cycles

``LiquidLimits/maxPartialDepth`` bounds how many partials can be open at once. A partial that renders itself, directly or through others, fails as soon as the cycle closes, with ``LimitKind/partialDepth``, instead of waiting for the limit. Partials and the blocks nested inside them also count together against a fixed bound of the stack a render may use, so even a raised ``LiquidLimits/maxPartialDepth`` cannot exhaust it.

## Topics

- ``PartialSource``
- ``PartialContent``
