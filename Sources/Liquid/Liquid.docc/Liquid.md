# ``Liquid``

A Liquid template engine for Swift, bounded for templates your application did not write.

## Overview

Liquid is a template language: text with `{{ output }}` and `{% tags %}` that read values your application passes in. This module parses Liquid into an immutable ``Template`` and renders it with your data, following Shopify Liquid 5, with every parse and render bounded by ``LiquidLimits``.

You configure an ``Environment`` once (its limits, its ``SyntaxMode``, its filters and custom tags) and parse every template with it. Parsing checks the whole template: malformed markup, an unknown filter, a source that is too large or nested too deeply each fail with a ``LiquidError`` that says what went wrong and where.

```swift
let environment = Environment()
let template = try environment.parse("{% for post in posts %}{{ post.title }}{% endfor %}", name: "index")
let output = try template.render(["posts": [["title": "Hello"], ["title": "Liquid"]]])
// output == "HelloLiquid"
```

Both ``Environment`` and ``Template`` are `Sendable` values that never change after they are made, so one environment can parse from any number of tasks at once and a template can be cached and rendered from any number of tasks at once.

The library is built for templates that come from somewhere other than your own code: written by the people who use your application, stored in a database, or loaded from a repository you do not control. Two defaults follow from that and differ from Shopify: parsing is ``SyntaxMode/strict``, and output is ``OutputEscaping/html``. <doc:ShopifyCompatibility> explains both.

> Note: This is a release before 0.1. Parsing, rendering with every standard tag, partials, escaping, values, limits, errors, syntax modes, the standard filters, the extension API and template analysis are complete.

## Topics

### Essentials

- <doc:GettingStarted>
- ``Environment``
- ``Template``

### Rendering and partials

- <doc:Rendering>
- <doc:Partials>
- <doc:Escaping>
- ``RenderOptions``
- ``OutputBuffer``

### Values

- <doc:WorkingWithValues>
- ``LiquidValue``
- ``LiquidObject``
- ``LiquidRange``
- ``LiquidDrop``
- ``AnyLiquidDrop``

### Limits and errors

- <doc:BoundingTemplates>
- <doc:Security>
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

### Filtering values

- <doc:Filters>
- ``Filter``
- ``FilterArguments``
- ``FilterContext``

### Extending

- <doc:Extending>
- ``LiquidTag``
- ``LiquidBlock``
- ``LiquidNode``
- ``TagParser``
- ``BlockClause``
- ``LiquidExpression``
- ``LiquidBody``
- ``RenderContext``
- ``LiquidInterrupt``
- ``PartialSource``
- ``PartialContent``
- ``NodeAnalysis``

### Analysing templates

- <doc:Analysis>
- ``TemplateAnalysis``
- ``TemplateVisitor``
- ``SyntaxNode``
