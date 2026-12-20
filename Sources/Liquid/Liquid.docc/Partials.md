# Partials

Split templates into reusable pieces with `render` and `include`, and tell the environment where to find them.

## Overview

A partial is a template that another template renders by name. The environment's ``PartialSource`` turns a name into source text, or into a template you already parsed:

```swift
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
let environment = Environment(partials: partials)
let template = try environment.parse(
    "{{ product.title }}: {% render 'price', amount: product.price, currency: 'EUR' %}")
let html = try template.render(["product": ["title": "Mug", "price": 12]])
// html == "Mug: <span class=\"price\">12 EUR</span>"
```

Return `nil` for a name you do not have: the render fails with ``LiquidError/Kind/render``, located at the tag. Throw to fail the render with your own error.

The name reaches your source exactly as the template wrote it, or as a variable held it for `include`: the library does not validate it. A source that reads files must reject names that leave its directory, such as `../secrets` or an absolute path, as the sample does.

The source is asked once per name in each render, however many tags use the name; the next render asks again. A source that serves many renders should cache parsed templates and return ``PartialContent/template(_:)``, which skips parsing. A partial given as source is parsed with the rendering environment and the render's limits, its source bytes count towards the render score, and its errors name the partial. The deadline is checked after each call to the source, so a slow source cannot hold a render past its time.

### render

`render` gives the partial a scope of its own. It sees the globals and the arguments the tag passes, and nothing the caller assigned; what it assigns stays inside it. Its `cycle` positions, `ifchanged` memory and `offset: continue` positions start fresh, and what it changes in them stays inside it. Its `increment` and `decrement` counters are its own too, but a counter whose name is a global starts from the global's value, as an `increment` outside a partial does. `self` in the partial reads the partial's own scope; a caller that wants the partial to read its variables by name passes its own `self` as an argument, such as `{% render 'card', page: self %}`, and `page.title` then reads the caller's `title` as it stands while the partial renders.

| Form | The partial sees |
|---|---|
| `{% render 'card', title: product.title %}` | `title` |
| `{% render 'card' with product %}` | `card`, the value of `product` |
| `{% render 'card' with product as item %}` | `item` |
| `{% render 'card' for products as item %}` | `item` and `forloop`, once per element |

A `break` or `continue` inside the partial ends only the partial. A partial rendered by `render` cannot use `include`.

### include

`include` renders the partial in the caller's scope, as if its text were pasted in: it reads and changes the caller's variables and counters, its `self` is the caller's, and a `break` inside it ends the caller's loop. Its name may be a variable, and with `with` or `for` and an array, it renders once per element.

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

``LiquidLimits/maxPartialDepth`` bounds how many partials can be open at once. A partial may render itself, directly or through others, as Shopify allows, so that a partial can render a tree such as nested comments or menus. Recursion that does not end fails with ``LimitKind/partialDepth`` once the chain reaches the limit. Partials and the blocks nested inside them also count together against a fixed bound of the stack a render may use, so even a raised ``LiquidLimits/maxPartialDepth`` cannot exhaust it.

### Timing partials

To see which partials a render spends its time in, pass a ``RenderObserver`` in ``RenderOptions/observer``. The render tells it each time it enters a partial and each time it leaves one, in order and on the task that renders, so an observer that keeps a stack of start times measures every partial, the partials inside it included:

```swift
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
```

The observer is given the name of the partial's template, ``Template/name``. A partial that fails, or that a limit or the deadline stops, is still left, as the error unwinds, so the times of a render that failed show where it spent them. An observer that records into its own storage, as this one does, is used by one render at a time; give each render its own.

## Topics

- ``PartialSource``
- ``PartialContent``
- ``RenderObserver``
