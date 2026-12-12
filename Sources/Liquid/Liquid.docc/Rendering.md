# Rendering

Render a parsed template with your data, as often as you need and from any number of tasks.

## Overview

``Template/render(_:)`` runs a template with the variables you pass in, its *globals*, and returns the output. A template is immutable, so rendering never changes it: parse each source once, keep the ``Template``, and render it from any task.

```swift
let environment = Environment()
let template = try environment.parse(
    "{% for product in collection.products %}<li>{{ product.title }}</li>{% endfor %}",
    name: "collection"
)
let html = try template.render([
    "collection": ["products": [["title": "Mug"], ["title": "Poster"]]]
])
// html == "<li>Mug</li><li>Poster</li>"
```

Rendering is synchronous. A render does not wait for anything, so the data it reads must already be in its globals, or in a ``LiquidDrop`` that returns what it already holds.

### Variables and scope

Globals are visible everywhere in the template and in its partials. `assign` and `capture` create variables visible from that point on, in the template and in the partials it renders with `include`. A loop variable, `forloop` and `tablerowloop` are visible only inside their loop. `increment` and `decrement` keep counters of their own, which start at 0, or at the value of a global integer of the same name, and do not change the variable that `assign` sets.

### Variables read by name: self

`self` is the scope as an object: a key read from it is the variable of that name, so a template can read a variable whose name it computes. `self.title` and `self['title']` read `title`, and `self[name]` the variable named by `name`:

```swift
let environment = Environment()
let template = try environment.parse(
    "{% for name in page.sections %}<h2>{{ self[name].title }}</h2>{% endfor %}",
    name: "page"
)
let html = try template.render([
    "page": ["sections": ["intro", "contact"]],
    "intro": ["title": "Welcome"],
    "contact": ["title": "Write to us"],
])
// html == "<h2>Welcome</h2><h2>Write to us</h2>"
```

A key is read as the template would read the variable there and then: an assigned variable before a global, a loop variable inside its loop, a counter, then a global. `size`, `first` and `last` are variables like any other: `self.size` reads `size`. A key that is not a string reads nothing, and so does `self.self`, unless something holds a variable named `self`, as in Shopify. `self` captured with `{% assign scope = self %}` keeps reading the scope it came from, as it stands when a key is read, so a variable assigned after the capture is there too.

The template and each partial that `render` enters each have one `self`, which their loops, captures and `include`d partials share, so two reads of it are equal, and the `self` of another of them is not. Partials follow their scope: `self` in a partial that `render` entered reads that partial's own scope, while a `self` the caller passes in as an argument keeps reading the caller's, and `include` shares the caller's `self`. Written out, `self` is `Liquid::SelfDrop`, the name of Shopify's class; it has no size and no elements, so `{{ self | size }}` is 0 and a loop over it renders its `else`. The standard filters that read a property of each value, such as `map`, `where` and `sort`, read a variable from it; a filter of your own receives a ``LiquidDrop`` that reads nothing.

A variable, counter or global named `self` hides the object, as in Shopify: `{% assign self = page %}` makes `self.title` read `page.title`. A global `self` that is nil does not, nor does `{% render 'card' with nil as self %}`, which leaves the partial its own `self`. A key read through `self` scores what reading the variable scores, plus a point for the step of the path and one for the drop read: `self.title` scores two points more than `title`. <doc:BoundingTemplates> lists every cost.

### Missing variables

What reading a variable that does not exist does depends on ``Environment/undefined``. In ``UndefinedMode/lenient``, the default and Shopify's behaviour, it is `nil`: it writes nothing, and is false in a condition. In ``UndefinedMode/strict`` it throws ``LiquidError/Kind/undefinedVariable``, with the path that was read:

```swift
let strict = Environment(undefined: .strict)
let page = try strict.parse("<h1>{{ page.title }}</h1>", name: "page")

do {
    _ = try page.render(["page": ["heading": "Welcome"]])
} catch let error as LiquidError where error.kind == .undefinedVariable {
    print(error)
    // Liquid undefined variable error (page:1:5): undefined variable page.title
}
```

The check applies wherever the template reads a variable: in output, in a condition, in a loop's collection and in a filter's arguments. A key read through `self` that names no variable fails the same way; `self` itself never does.

### Settings for one render

``RenderOptions`` changes the settings of one render without building another environment: its limits, a deadline, the moment and UTC offset that filters working with dates read from their ``FilterContext``, and the registers your custom tags and filters read (see <doc:Extending>).

```swift
let options = RenderOptions(
    limits: LiquidLimits(maxOutputBytes: 64 * 1024),
    deadline: .now + .milliseconds(250),
    now: 1_767_225_600,
    utcOffset: 3_600
)
let output = try template.render(["collection": ["products": []]], options: options)
```

``RenderOptions/limits`` replaces the environment's limits for this render. ``RenderOptions/deadline`` is the moment the render must finish by; the earlier of it and ``LiquidLimits/maxRenderDuration``, 5 seconds by default, applies. Without ``RenderOptions/now``, a render reads the wall clock once when it starts, so every filter in one render sees the same moment; pass it to render the same output every time. ``RenderOptions/utcOffset`` must be within ±18 hours, or the render throws ``LiquidError/Kind/argument``.

### Render into a buffer

To build one response from several renders, or to reuse memory between renders, append to an ``OutputBuffer``:

```swift
var buffer = OutputBuffer(reservingCapacity: 4_096)
let item = try environment.parse("<li>{{ article.title }}</li>", name: "item")
for title in ["Release notes", "Roadmap"] {
    try item.render(["article": ["title": .string(title)]], into: &buffer)
}
// buffer.text == "<li>Release notes</li><li>Roadmap</li>"
// buffer.byteCount == 38
```

Each render counts only the bytes it appends against ``LiquidLimits/maxOutputBytes``. When a render throws, the buffer keeps what was written before the error; call ``OutputBuffer/removeAll()`` to start again.

### Errors while rendering

Every error a render throws is a ``LiquidError`` located at the tag or output that raised it, in the template or partial it is in:

- ``LiquidError/Kind/limitExceeded(_:)`` when a limit is breached; <doc:BoundingTemplates> lists them.
- ``LiquidError/Kind/undefinedVariable`` in ``UndefinedMode/strict``.
- ``LiquidError/Kind/argument`` for a value a tag or filter cannot use, such as a string compared with a number by `<`, or a `for` loop whose `limit` is not a number.
- ``LiquidError/Kind/render`` for anything else, such as a partial that cannot be found, arithmetic that overflows, or an error a filter throws that is not a ``LiquidError``.

A ``LiquidError`` a filter or partial source throws keeps its own location if it has one, and gets the location of the tag otherwise.

## Topics

- ``Template``
- ``RenderOptions``
- ``OutputBuffer``
- ``UndefinedMode``
