<div align="center">

# swift-liquid

**A [Liquid](https://shopify.github.io/liquid/) template engine for Swift, bounded for templates you did not write.**

[![CI](https://github.com/franciscobretal/swift-liquid/actions/workflows/ci.yml/badge.svg)](https://github.com/franciscobretal/swift-liquid/actions/workflows/ci.yml)
[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Ffranciscobretal%2Fswift-liquid%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/franciscobretal/swift-liquid)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Ffranciscobretal%2Fswift-liquid%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/franciscobretal/swift-liquid)
[![Documentation](https://img.shields.io/badge/documentation-DocC-blue.svg)](https://franciscobretal.com/swift-liquid/documentation/liquid/)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

swift-liquid parses and renders Liquid templates as Shopify Liquid 5 does, in pure Swift with no dependencies. It is built for one hard case: rendering templates written by other people, inside a long-running process. Whatever the template, a render ends with output or an error, within limits that are on by default; it does not hang, crash or exhaust memory or the stack.

```swift
import Liquid

let environment = Environment()
let template = try environment.parse("Hello, {{ author.name }}.", name: "greeting")
let output = try template.render(["author": ["name": "Ada"]])
// Hello, Ada.
```

**[Documentation](https://franciscobretal.com/swift-liquid/documentation/liquid/)** · [Changelog](CHANGELOG.md) · [Benchmarks](Benchmarks/README.md)

## Features

- **Bounded by default.** Source size, nesting, loop iterations, work done, output size, memory and time each have a limit that is on without configuration.
- **Shopify-compatible.** Every standard tag and all 61 standard filters of Shopify Liquid 5, measured by the [Golden Liquid](https://github.com/jg-rp/golden-liquid) suite and Shopify's [liquid-spec](https://github.com/Shopify/liquid-spec).
- **Errors you can act on.** Every error and warning has a kind, a message and a location: template, line, column and byte offset.
- **Safe output.** Every `{{ }}` is HTML-escaped by default, with a `.safe` value for HTML you have already sanitized.
- **Extensible.** Custom filters, tags, blocks, drops and partial sources, each held to the same limits as the standard ones.
- **Inspectable.** `analyze` lists the variables, filters, tags and partials a template uses, before it ever renders.
- **Built for concurrency.** `Environment` and `Template` are immutable and `Sendable`: parse once, render from any task.
- **No dependencies.** One module, Swift 6 language mode, strict concurrency, Linux and Apple platforms.

## Installation

Add the package to your `Package.swift`:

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

Then `import Liquid`.

## Quick start

Build one `Environment` per configuration and share it. Parse each template once and keep the `Template`: it is immutable, so it can be cached and rendered from any task.

```swift
import Liquid

let environment = Environment()

let source = """
    <article>
      <h1>{{ post.title }}</h1>
      {% if post.tags.size > 0 %}
        <ul>{% for tag in post.tags %}<li>{{ tag }}</li>{% endfor %}</ul>
      {% endif %}
    </article>
    """

do {
    let template = try environment.parse(source, name: "posts/show")
    // Cache `template` and render it as often as needed.
    let html = try template.render([
        "post": ["title": "Parsing Liquid in Swift", "tags": ["swift", "liquid"]]
    ])
    print(html)
} catch let error as LiquidError {
    print(error)
}
```

Parsing checks the whole template, so a problem is reported once, when a template is saved, not each time it renders. [Getting started](https://franciscobretal.com/swift-liquid/documentation/liquid/gettingstarted) and [Rendering](https://franciscobretal.com/swift-liquid/documentation/liquid/rendering) cover the rest: scopes, missing variables, and settings for a single render, such as a deadline:

```swift
let options = RenderOptions(deadline: .now + .milliseconds(100))
let preview = try environment.parse("<h1>{{ post.title }}</h1>", name: "preview")
let html = try preview.render(["post": ["title": "Draft"]], options: options)
```

## Limits and security

Every limit has a default, and you lower or raise them in `LiquidLimits`:

```swift
var limits = LiquidLimits.default
limits.maxSourceBytes = 256 * 1024
limits.maxLoopIterations = 100_000
limits.maxOutputBytes = 2 * 1024 * 1024
limits.maxRenderDuration = .milliseconds(200)

let environment = Environment(limits: limits)
```

| Limit | Default | Bounds | Enforced |
|---|---|---|---|
| `maxSourceBytes` | 1 MiB | UTF-8 bytes of template source | when parsing, before any work |
| `maxParseDepth` | 100 (at most 128) | nesting of blocks, and separately of expressions | when parsing, before each nested level |
| `maxPartialDepth` | 32 | the chain of `render` and `include` | when rendering, before each partial loads |
| `maxLoopIterations` | 1,000,000 | loop iterations across one render | when rendering, before each iteration |
| `maxRenderScore` | 10,000,000 | work: nodes, iterations, comparisons, filter calls, path steps, and each 32 bytes of text scanned or hashed; about 1.5 s of a release build at most | when rendering, before the work |
| `maxOutputBytes` | 8 MiB | UTF-8 bytes of output | when rendering, before each write |
| `maxAssignBytes` | 8 MiB | all `assign` and `capture` values of one render, added up; each filter result | when rendering, before the value is stored |
| `maxRenderDuration` | 5 seconds | wall-clock time of one render, and of one analysis | when rendering, as the render score grows, every 64 loop iterations, after loading a partial, and within long filter calls |

Going over a limit throws a `LiquidError` whose kind is `.limitExceeded(_:)`, naming the limit and where the template reached it. [Bounding templates](https://franciscobretal.com/swift-liquid/documentation/liquid/boundingtemplates) explains each limit and how to choose it, and [Security](https://franciscobretal.com/swift-liquid/documentation/liquid/security) states the threat model: what a template cannot do, and what stays your application's job.

The library has no forced unwraps, `fatalError`, `precondition` or unsafe APIs. Its parser, renderer, JSON reader, analysis and filters are fuzzed with libFuzzer, and its tests run under the address, thread and undefined-behaviour sanitizers.

## Errors and syntax modes

A `LiquidError` has a `kind` to match on, a `message`, and a `location` with the template name, line, column and byte offset:

```swift
do {
    _ = try Environment().parse("{% if post.draft %}Draft{% endunless %}", name: "post")
} catch let error as LiquidError {
    print(error)
    // Liquid syntax error (post:1:25): 'endunless' is not a valid delimiter for if tags. use endif
}
```

Parsing is strict by default: malformed markup and unknown filters are errors. `Environment(syntax: .warn)` recovers as Shopify's lax parser does and records each problem in `Template.warnings`; `.lax` recovers silently. See [Errors and locations](https://franciscobretal.com/swift-liquid/documentation/liquid/errorsandlocations) and [Syntax modes](https://franciscobretal.com/swift-liquid/documentation/liquid/syntaxmodes).

## Values

Templates read `LiquidValue`s: `nil`, booleans, integers, doubles, strings, arrays, insertion-ordered objects, ranges, HTML marked safe, and *drops*, your own objects read key by key. Swift literals build them directly, and `LiquidValue(json:)` reads JSON keeping every object's keys in the document's order, as Shopify's Ruby does:

```swift
import Liquid

let document = try LiquidValue(json: #"{"post": {"title": "Hello", "tags": ["swift", "liquid"]}}"#)
var globals: [String: LiquidValue] = [:]
if case .object(let variables) = document {
    for (name, value) in variables {
        globals[name] = value
    }
}
let html = try Environment().parse("{{ post.title }}: {{ post.tags | join: ', ' }}").render(globals)
// html == "Hello: swift, liquid"
```

`LiquidValue` is also `Decodable`. See [Working with values](https://franciscobretal.com/swift-liquid/documentation/liquid/workingwithvalues).

## Partials and escaping

`{% render 'name' %}` renders a partial in a scope of its own, and `{% include 'name' %}` shares the caller's scope. Partials come from a `PartialSource` you give the environment, so the library never touches the file system. See [Partials](https://franciscobretal.com/swift-liquid/documentation/liquid/partials).

Every `{{ }}` output is HTML-escaped unless its value is `.safe`; the escaping filters return safe HTML, so nothing is escaped twice. `Environment(outputEscaping: .none)` turns escaping off. See [Escaping](https://franciscobretal.com/swift-liquid/documentation/liquid/escaping).

## Filters and extending

Every environment has Shopify's 61 standard filters, each with Shopify's arguments, results and error messages; [Filters](https://franciscobretal.com/swift-liquid/documentation/liquid/filters) lists them. Add your own by passing them to the environment:

```swift
let excerpt = Filter(name: "excerpt") { input, _ in
    guard case .string(let text) = input else {
        return input
    }
    return .string(text.split(separator: " ").prefix(20).joined(separator: " "))
}

let environment = Environment(filters: [excerpt])
let template = try environment.parse("<p>{{ post.body | excerpt }}</p>", name: "post")
let html = try template.render(["post": ["body": "A short body"]])
// <p>A short body</p>
```

Custom tags and blocks read their markup with the same parser the standard tags use, and render through a context that counts everything they do against the render's limits. A block can keep its body as written, as `raw` does; a tag can render a partial as `render` does; and one tag type can be registered under several names. [Extending](https://franciscobretal.com/swift-liquid/documentation/liquid/extending) covers filters, tags, blocks, drops and partial sources.

## Analysis

`analyze` reads a template without rendering it: the variables it reads, split into globals, which may read your data, and locals the template has set itself; the filters and tags it uses; and every partial with its arguments.

```swift
struct Snippets: PartialSource {
    let sources: [String: String]

    func partial(named name: String) throws -> PartialContent? {
        sources[name].map(PartialContent.source)
    }
}

let environment = Environment(partials: Snippets(sources: ["byline": "By {{ author.name }}"]))
let post = try environment.parse(
    "<h1>{{ post.title | escape }}</h1>{% for tag in post.tags %}{{ tag }}{% endfor %}{% render 'byline', author: post.author %}",
    name: "post")
let report = post.analyze(followingPartials: true)
let globals = report.globals.map(\.lookup.description)
// globals == ["post.title", "post.tags", "post.author"]
let arguments = report.partials.map { "\($0.name ?? "?")(\($0.arguments.map(\.name).joined(separator: ", ")))" }
// arguments == ["byline(author)"]
let filters = report.filters.map(\.name)
// filters == ["escape"]
```

A `TemplateVisitor` walks the syntax tree for checks of your own. See [Analysis](https://franciscobretal.com/swift-liquid/documentation/liquid/analysis).

## Shopify compatibility

The target is **Shopify Liquid 5**. Two suites, vendored in `Tests/ConformanceTests`, render every case with Shopify's behaviour:

- [Golden Liquid](https://github.com/jg-rp/golden-liquid): all 1,132 cases that apply pass.
- Shopify's [liquid-spec](https://github.com/Shopify/liquid-spec): 2,709 of the 2,754 runs that apply pass.

Every case that does not pass is listed with its reason in [`skip-list.json`](Tests/ConformanceTests/Resources/skip-list.json): 31 for the `self` object, which is not supported ([#20](https://github.com/franciscobretal/swift-liquid/issues/20)), 9 for an unknown filter, which strict mode rejects on purpose, and 5 others.

Two defaults differ from Shopify on purpose, because both fail safe for templates you did not write: parsing is strict where Shopify's is lax, and output is HTML-escaped where Shopify never escapes. Shopify's behaviour is one line away:

```swift
let environment = Environment(syntax: .lax, outputEscaping: .none)
```

[Shopify compatibility](https://franciscobretal.com/swift-liquid/documentation/liquid/shopifycompatibility) lists every deliberate difference.

## Performance

Templates are parsed once and rendered many times. On an Apple M4, a collection page of 1,000 products renders in 6.7 ms, and its template parses in 12 µs. On the same workloads, with each output checked to be the same byte for byte, swift-liquid renders 1.3 to 21 times faster than the other Liquid engines for Swift and parses about 3 times faster.

[`Benchmarks/`](Benchmarks/README.md) has the workloads, the [full comparison](Benchmarks/README.md#results), and the regression guard that every pull request passes: allocation counts held to a stored baseline, and time compared with the base branch.

## Requirements

| | |
|---|---|
| Swift | 6.0 or later |
| Linux | any distribution with a Swift 6 toolchain; CI runs Swift 6.0 to 6.4 on Ubuntu 24.04 |
| Apple | macOS 13, iOS 16, tvOS 16, watchOS 9 |

Before 1.0, a minor version may change the public API; the [changelog](CHANGELOG.md) says when one does.

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first; [ARCHITECTURE.md](ARCHITECTURE.md) has the design and the rules every review checks.

## Security

A template that crashes the process, gets past a limit, or reads data it should not is a vulnerability. Report it privately as described in [SECURITY.md](SECURITY.md), never in a public issue.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
