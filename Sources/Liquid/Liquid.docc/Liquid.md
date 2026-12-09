# ``Liquid``

A Liquid template engine for Swift, bounded for templates your application did not write.

## Overview

Liquid is a template language: text with `{{ output }}` and `{% tags %}` that read values your application passes in. This module parses Liquid into an immutable ``Template``, following Shopify Liquid 5, with every parse and render bounded by ``LiquidLimits``.

You configure an ``Environment`` once (its limits, its ``SyntaxMode``, its filters and custom tags) and parse every template with it. Parsing checks the whole template: malformed markup, an unknown filter, a source that is too large or nested too deeply each fail with a ``LiquidError`` that says what went wrong and where.

```swift
let environment = Environment()
let template = try environment.parse("{% for post in posts %}{{ post.title }}{% endfor %}", name: "index")
```

Both ``Environment`` and ``Template`` are `Sendable` values that never change after they are made, so one environment can parse from any number of tasks at once and a template can be cached and shared.

The library is built for templates that come from somewhere other than your own code: written by the people who use your application, stored in a database, or loaded from a repository you do not control. Two defaults follow from that and differ from Shopify: parsing is ``SyntaxMode/strict``, and output is ``OutputEscaping/html``. <doc:ShopifyCompatibility> explains both.

> Note: This is a release before 0.1. Parsing, values, limits, errors and syntax modes are complete. Rendering, the standard filters, the rest of the extension API and template analysis are not built yet; their articles are added as they land.

## Topics

### Essentials

- <doc:GettingStarted>
- ``Environment``
- ``Template``

### Values

- <doc:WorkingWithValues>
- ``LiquidValue``
- ``LiquidObject``
- ``LiquidRange``
- ``LiquidDrop``
- ``AnyLiquidDrop``

### Limits and errors

- <doc:BoundingTemplates>
- <doc:ErrorsAndLocations>
- ``LiquidLimits``
- ``LimitKind``
- ``LiquidError``
- ``TemplateLocation``

### Syntax modes and options

- <doc:SyntaxModes>
- <doc:ShopifyCompatibility>
- ``SyntaxMode``
- ``UndefinedMode``
- ``OutputEscaping``

### Extending

- ``Filter``
- ``FilterArguments``
- ``LiquidTag``
- ``LiquidNode``
- ``PartialSource``
- ``PartialContent``
