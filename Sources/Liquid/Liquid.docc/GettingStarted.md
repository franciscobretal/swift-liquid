# Getting started

Parse a template, read the errors it reports, and render it with your data.

## Overview

Every template is parsed with an ``Environment``. The environment holds the configuration: the ``LiquidLimits``, the ``SyntaxMode``, the filters and custom tags the templates may use. Build one per configuration and share it; it is a `Sendable` value that never changes.

### Add the package

Add swift-liquid to the dependencies of your `Package.swift`, and its `Liquid` product to your target:

<!-- untested: package manifest -->
```swift
dependencies: [
    .package(url: "https://github.com/franciscobretal/swift-liquid.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "Liquid", package: "swift-liquid"),
    ]),
]
```

Then `import Liquid` where you use it. The package has no dependencies of its own.

### Parse a template

``Environment/parse(_:name:)`` turns source text into a ``Template``. The name is what errors report as the location, so give it something a person can find, such as a file path.

```swift
let environment = Environment()

let source = """
    <h1>{{ page.title }}</h1>
    {% for section in page.sections %}
      <h2 id="{{ section.slug }}">{{ section.heading }}</h2>
    {% endfor %}
    """

let template = try environment.parse(source, name: "docs/page")
```

A template is immutable and `Sendable`. Parse each source once, cache the ``Template``, and use it from any task.

### Render it

``Template/render(_:)`` runs the template with the variables you pass, and returns the output:

```swift
let html = try template.render([
    "page": [
        "title": "Installation",
        "sections": [["slug": "requirements", "heading": "Requirements"]],
    ]
])
```

Values are ``LiquidValue``s, which Swift literals build directly; <doc:WorkingWithValues> shows how to pass your own types and JSON. <doc:Rendering> covers scope, missing variables, and settings for one render.

### Read an error

When the source is not valid Liquid, parsing throws a ``LiquidError``. Its ``LiquidError/kind`` says what kind of problem it is, its ``LiquidError/message`` explains it, and its ``LiquidError/location`` points at it.

```swift
do {
    _ = try environment.parse("<ul>\n{% for tag in page.tags %}<li>{{ tag }}</li>\n", name: "docs/tags")
} catch let error as LiquidError {
    print(error)
    // Liquid syntax error (docs/tags:2:1): 'for' tag was never closed
}
```

See <doc:ErrorsAndLocations> for every kind of error and how locations are counted.

### Add a filter

Every environment has the standard filters, from `abs` to `where`, which <doc:Filters> describes. Add your own by passing them to ``Environment/init(limits:syntax:undefined:outputEscaping:filters:partials:allowsInclude:)``; one with a standard filter's name replaces it. Filters are resolved when a template is parsed, so in ``SyntaxMode/strict`` a template that uses a filter the environment does not define fails with ``LiquidError/Kind/undefinedFilter``:

```swift
let slugify = Filter(name: "slugify") { input, _ in
    guard case .string(let text) = input else {
        return input
    }
    return .string(text.lowercased().split(separator: " ").joined(separator: "-"))
}

let withFilters = Environment(filters: [slugify])
let heading = try withFilters.parse("<h2 id=\"{{ section.heading | slugify }}\">", name: "docs/heading")
```

### Accept templates from other people

The defaults suit templates written by people other than you: every limit is on, parsing is strict, and output is HTML-escaped (<doc:Escaping>). <doc:BoundingTemplates> explains each limit and how to choose them, and <doc:SyntaxModes> explains when to use the ``SyntaxMode/warn`` and ``SyntaxMode/lax`` modes instead.
