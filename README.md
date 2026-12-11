<div align="center">

# swift-liquid

**A [Liquid](https://shopify.github.io/liquid/) template engine for Swift, bounded for templates you did not write.**

[![CI](https://github.com/franciscobretal/swift-liquid/actions/workflows/ci.yml/badge.svg)](https://github.com/franciscobretal/swift-liquid/actions/workflows/ci.yml)
[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Ffranciscobretal%2Fswift-liquid%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/franciscobretal/swift-liquid)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Ffranciscobretal%2Fswift-liquid%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/franciscobretal/swift-liquid)
[![Documentation](https://img.shields.io/badge/documentation-DocC-blue.svg)](https://franciscobretal.com/swift-liquid/documentation/liquid/)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

> [!NOTE]
> **Status: 0.1.** The engine is complete for Shopify Liquid 5: every standard tag and filter, partials, HTML escaping, the three syntax modes, every limit, the extension API and template analysis. Before 1.0, a minor version may change the public API; the [changelog](CHANGELOG.md) says when one does.

## Contents

- [At a glance](#at-a-glance)
- [Why swift-liquid](#why-swift-liquid)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Rendering untrusted templates](#rendering-untrusted-templates)
- [Errors and locations](#errors-and-locations)
- [Syntax modes](#syntax-modes)
- [Data](#data)
- [Filters](#filters)
- [Extending](#extending)
- [Analysis](#analysis)
- [Compatibility](#compatibility)
- [Performance](#performance)
- [Requirements](#requirements) · [Documentation](#documentation) · [Roadmap](#roadmap) · [Contributing](#contributing) · [Security](#security) · [License](#license)

## At a glance

Parse a template once, then render it as many times as you need, from any number of tasks:

```swift
import Liquid

let environment = Environment()
let template = try environment.parse("Hello, {{ author.name }}.", name: "greeting")
let output = try template.render(["author": ["name": "Ada"]])
// Hello, Ada.
```

Parsing checks the whole template and reports every problem with its location, so a template is checked once, when it is saved, not each time it renders.

## Why swift-liquid

| | |
|---|---|
| **Bounded by default** | Every limit is on without configuration: source size, nesting, loop iterations, work done, output size, memory built by `assign` and `capture`, partial depth and time. A template that goes over one fails with an error. Whatever the template, and whatever cyclic or oversized values the application passes in, a render ends with output or an error, within the limits; it does not hang, crash or exhaust the process's stack. |
| **Errors you can act on** | Every error and warning carries a kind, a message and a location (template, line, column, byte offset). Where Shopify reports the same problem, the message uses Shopify's wording. |
| **Shopify-compatible** | The target is Shopify Liquid 5, measured by the [Golden Liquid](https://github.com/jg-rp/golden-liquid) suite and Shopify's [liquid-spec](https://github.com/Shopify/liquid-spec). Every case that does not pass is listed with its reason. |
| **Safe output** | HTML escaping of every `{{ }}` is the default, with a `.safe` value for HTML you have already sanitized. |
| **Extensible** | Custom filters, tags, blocks, drops and partial sources, with names checked when the environment is built, and every custom tag held to the same limits as the standard ones. |
| **Inspectable** | `analyze` lists the variables, filters, tags and partials a template uses, following its partials, before it ever renders, and a visitor walks the syntax tree for checks of your own. |
| **Built for concurrency** | `Environment` and `Template` are immutable and `Sendable`. Parse once, share the template, use it from any task. |
| **No dependencies** | One module, Swift 6 language mode, strict concurrency, Linux and Apple platforms. |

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

Then `import Liquid`. The package has no dependencies of its own.

## Quick start

Build one `Environment` per configuration and share it. Parse each template once and keep the `Template`: it is immutable, so it can be cached and used from any task.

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

`render` is synchronous and bounded by every limit below. To build one response from several renders, append to an `OutputBuffer` with `render(_:into:)`; to change the limits or set a deadline for one render, pass `RenderOptions`:

```swift
let options = RenderOptions(deadline: .now + .milliseconds(100))
let preview = try environment.parse("<h1>{{ post.title }}</h1>", name: "preview")
let html = try preview.render(["post": ["title": "Draft"]], options: options)
```

Partials come from a `PartialSource` you give the environment: `{% render 'name' %}` renders one in a scope of its own, and `{% include 'name' %}`, deprecated in Shopify, shares the caller's scope unless you turn it off with `allowsInclude: false`.

Every environment has Shopify's standard filters, so `{{ post.title | upcase }}` parses in strict mode; a filter the environment does not define is an error when the template is parsed, not when it is shown.

## Rendering untrusted templates

swift-liquid is built for templates written by people you do not fully trust. Every limit has a default, and you lower or raise them in `LiquidLimits`:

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

`maxParseDepth` is clamped to `LiquidLimits.maxSafeParseDepth` (128), the depth at which parsing and freeing a template fit in a 512 KiB thread stack; rendering bounds how deeply partials and their blocks nest in the same way. Rendering at that bound fits 512 KiB in release builds; a debug build needs a 1 MiB stack. Going over a limit throws a `LiquidError` whose kind is `.limitExceeded(_:)`, naming the limit, located where the template reached it.

## Errors and locations

Parsing fails with a `LiquidError`: a `kind` to match on, a `message`, and a `location` with the template name, line, column and byte offset.

```swift
do {
    _ = try Environment().parse("{% if post.draft %}Draft{% endunless %}", name: "post")
} catch let error as LiquidError {
    print(error)
    // Liquid syntax error (post:1:25): 'endunless' is not a valid delimiter for if tags. use endif
}
```

| Kind | Raised when |
|---|---|
| `.syntax` | the template is not valid Liquid |
| `.undefinedFilter` | a filter the environment does not define, in strict mode |
| `.limitExceeded(_:)` | a limit was breached; the payload names which |
| `.argument` | a value cannot be used: a custom tag whose name is taken, or, while rendering, a value a tag or filter cannot use, with Shopify's message where it has one: `wrong number of arguments (given 1, expected 2)` |
| `.undefinedVariable` | a missing variable was read, with `undefined: .strict` |
| `.render` | rendering failed for another reason, such as a missing partial, a filter dividing by zero, or an error thrown by your own filter |

Messages that Shopify also produces use Shopify's wording and are kept stable. Other messages may be reworded, so match on `kind`, not on `message`.

## Syntax modes

| Mode | Malformed markup | Unknown filter | Use it for |
|---|---|---|---|
| `.strict` *(default)* | error | error | templates you accept from others: problems surface when the template is saved, not when it is shown |
| `.warn` | recovered as Shopify's lax parser recovers it, and recorded | kept, and recorded | moving templates written for Shopify, while you fix what it reports |
| `.lax` | recovered silently | kept | exact Shopify behaviour |

In `.warn` mode, `Template.warnings` holds the first 100 problems, each a `LiquidError` with its location; `omittedWarningCount` counts the rest, so a hostile template cannot make the parser store one warning per tag.

```swift
let environment = Environment(syntax: .warn)
let template = try environment.parse("{{ post.title post.author }}", name: "post")

for warning in template.warnings {
    print(warning)
    // Liquid syntax error (post:1:15): Expected the end of the markup but found 'post'
}
```

## Data

Templates read `LiquidValue`s: `nil`, booleans, integers, doubles, strings, arrays, insertion-ordered objects, ranges, HTML marked safe, and *drops* (your own objects, read key by key). Swift literals build them directly:

```swift
let globals: [String: LiquidValue] = [
    "post": [
        "title": "Parsing Liquid in Swift",
        "tags": ["swift", "liquid"],
        "word_count": 1_200,
        "draft": false,
    ]
]
```

`LiquidValue(json:)` reads JSON into values, from UTF-8 bytes or a `String`, and keeps every object's keys in the document's order, as Ruby's hashes do, so `for` loops over objects, `first` and printed objects match Shopify's output. Numbers and repeated keys are read as Ruby reads them; the grammar is strict RFC 8259. Reading never recurses, takes linear time, and caps nesting at 128 levels, a cap a host may lower but not raise. A template's globals are a dictionary, so unwrap a document's top-level object into it:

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

A malformed document throws `LiquidJSONError` with the byte offset, line and column of the problem. `LiquidValue` is also `Decodable`, for data that already goes through `JSONDecoder`, though `JSONDecoder` does not keep the order of an object's keys; `decoder.userInfo.liquidMaxDecodingDepth` lowers its nesting cap.

## Filters

Every environment defines the 61 standard filters of Shopify Liquid 5: text (`append`, `capitalize`, `replace`, `split`, `truncate`, …), HTML and URL (`escape`, `strip_html`, `url_encode`, `base64_encode`, …), arrays (`where`, `map`, `sort`, `uniq`, `sum`, …), math (`plus`, `divided_by`, `round`, …), `default` and `date`. Each follows Shopify's Ruby, with its defaults and its error messages, and passes every Golden Liquid filter case; the few deliberate differences are listed in the [Filters](https://franciscobretal.com/swift-liquid/documentation/liquid/filters) article.

They are built for input you do not control:

- Every string or array a filter builds is checked against `maxAssignBytes` before it is allocated, and a range is never expanded past it.
- Integer arithmetic is checked: overflow and division by zero are errors, never a crash or a wrong number.
- No filter uses regular expressions, and every search is linear, whatever the pattern.
- Under HTML escaping, no plain text comes out unescaped and safe HTML is not escaped twice: `escape` returns `.safe` HTML, `append`, `prepend`, `join` and `newline_to_br` escape the plain text they join to safe HTML, and filters that could rewrite markup, such as `replace` or `truncate`, return plain text that output escapes whole.

Dates need no Foundation and no time zone database. `"now"` is the moment you pass in `RenderOptions`, or the moment the render started, and dates are shown at the UTC offset you pass, or the one a date string names. A filter can be called directly with the context a render would give it:

```swift
let date = Environment().filters["date"]
let context = FilterContext(now: 1_700_000_000, utcOffset: 3600)
let stamp = try date?.function("now", FilterArguments(positional: ["%b %-d, %Y %H:%M"]), context)
// "Nov 14, 2023 23:13"
```

The *Filters* article of the documentation lists every filter with its arguments and errors, the date forms that are read, and the few behaviours that differ from Shopify.

## Extending

Filters are values you add to an environment. The parser resolves them, and rendering calls them with their input and arguments.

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

A filter that needs the render's limits, the moment and UTC offset to work with dates, or values you pass per render in `RenderOptions(registers:)`, takes a third parameter, a `FilterContext`. A filter with a standard filter's name replaces it, as Shopify allows.

A custom tag reads its markup with a `TagParser`, the same reader the standard tags use, and returns a node that renders through a `RenderContext`:

```swift
struct ShoutTag: LiquidTag {
    static let name = "shout"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        ShoutNode(value: try parser.parseFilteredExpressionToEnd())
    }
}
```

```swift
struct ShoutNode: LiquidNode {
    let value: LiquidExpression

    func render(into context: inout RenderContext) throws {
        guard case .string(let text) = try context.evaluate(value) else {
            return
        }
        try context.write(.string(text.uppercased()))
    }
}
```

```swift
let environment = try Environment(tags: [ShoutTag.self])
let template = try environment.parse("{% shout product.title | append: '!' %}")
let output = try template.render(["product": ["title": "Hat"]])
// output == "HAT!"
```

A `LiquidBlock` is a tag with a body, `{% repeat 3 %}…{% else %}…{% endrepeat %}`, whose node renders its bodies as often as it needs. Everything a node does through its context counts against the render's limits: the output size, the render score, the deadline, loop iterations, assignments and nesting, so a template cannot use your tags to escape them. A tag whose name is taken, by a standard tag or another of yours, is an error when the environment is built. Drops (`LiquidDrop`) and partial sources (`PartialSource`) complete the extension points; the [Extending](https://franciscobretal.com/swift-liquid/documentation/liquid/extending) article of the documentation covers all five.

## Analysis

`analyze` reads a template without rendering it: the variables it reads, split into globals, which may read the host's data, and locals the template has certainly set itself (with Shopify's scoping for `assign`, loops, `render` and `include`), the filters and tags it uses, and every partial with its arguments. Following partials loads them from the partial source and analyses them where they render, within the environment's limits:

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

A partial that cannot be followed is listed in `report.problems` rather than thrown. Custom tags take part with no extra code, and a `TemplateVisitor` walks the syntax tree for checks of your own; the [Analysis](https://franciscobretal.com/swift-liquid/documentation/liquid/analysis) article of the documentation covers both.

## Compatibility

The target is **Shopify Liquid 5**. Conformance is measured by two suites, vendored in `Tests/ConformanceTests`, whose runner renders every case with Shopify's behaviour: each valid template must render Shopify's output, and each invalid one must fail, when parsed or when rendered.

- [Golden Liquid](https://github.com/jg-rp/golden-liquid): all 1,132 cases that apply pass; the other 2 are for a stricter mode Shopify added after 5.10.
- Shopify's [liquid-spec](https://github.com/Shopify/liquid-spec), converted to JSON by `scripts/convert-liquid-spec` at a pinned commit: 2,709 of the 2,754 runs that apply pass. Cases that need Ruby's own test objects or data JSON cannot hold, inline errors, strict2 or Shopify's platform are left out by category; the [Shopify Compatibility](https://franciscobretal.com/swift-liquid/documentation/liquid/shopifycompatibility) article counts them.

Every case that runs and does not pass is listed in [`skip-list.json`](Tests/ConformanceTests/Resources/skip-list.json) with its reason: 31 for `self`, which is not implemented yet ([#20](https://github.com/franciscobretal/swift-liquid/issues/20)), 9 for an unknown filter, which strict mode rejects on purpose, and 5 others. A test fails when a listed case starts passing, so the list cannot go stale.

Two defaults differ from Shopify on purpose, because both fail safe for templates you did not write:

| Setting | swift-liquid | Shopify |
|---|---|---|
| `syntax` | `.strict` | lax |
| `outputEscaping` | `.html` | never escapes |

Shopify's behaviour is one line away:

```swift
let environment = Environment(syntax: .lax, outputEscaping: .none)
```

## Performance

Templates are parsed once and rendered many times, so parsing and rendering are measured apart, on realistic workloads: a collection page of 1,000 products, nested loops, an escaped page of output, a layout with partials, deep lookups, chains of each group of filters, a 230 KB template, and decoding a 1.2 MB JSON catalog. [`Benchmarks/`](Benchmarks) is a package of its own, so the library keeps no dependencies; its [README](Benchmarks/README.md) explains how to run the benchmarks, compare a change with `main`, and update the baseline, and [compares swift-liquid with the other Liquid engines for Swift](Benchmarks/README.md#results).

A profiling pass took each render workload through a profiler and removed what did not need doing: run-time exclusivity checks on the renderer's state, hashing a name to find a loop variable, arithmetic and escaping that went through text. Rendering now executes 16 % to 58 % fewer instructions than before the pass, depending on the workload, with every limit and charge as it was: each workload's render score and output are the same, byte for byte.

Every pull request is checked against a regression: allocation counts must stay within 1 % of the stored baseline, and no median render or parse time may be more than 25 % slower than on the base branch.

## Requirements

| | |
|---|---|
| Swift | 6.0 or later |
| Linux | Ubuntu 22.04 and later, and other distributions with a Swift toolchain |
| Apple | macOS 13, iOS 16, tvOS 16, watchOS 9 |

## Documentation

- **[API reference and guides](https://franciscobretal.com/swift-liquid/documentation/liquid/)**: the DocC documentation of `main`, with an article for each part of the library: getting started, rendering, partials, escaping, values, limits, security, errors, syntax modes, filters, extending, analysis and Shopify compatibility. The [Swift Package Index](https://swiftpackageindex.com/franciscobretal/swift-liquid/documentation) hosts it for each release. To build it yourself, run `scripts/docs`; the source is in `Sources/Liquid/Liquid.docc`.
- [Changelog](CHANGELOG.md): what each release adds and changes.
- [Architecture](ARCHITECTURE.md): the design, the limits, and the rules every change follows.

## Roadmap

| Milestone | Status |
|---|---|
| [1–2. Foundation, lexer, parser and AST](https://github.com/franciscobretal/swift-liquid/pull/1) | done |
| [3. Renderer](https://github.com/franciscobretal/swift-liquid/issues/2) | done |
| [4. Standard filters](https://github.com/franciscobretal/swift-liquid/issues/3) | done |
| [5. Conformance](https://github.com/franciscobretal/swift-liquid/issues/4) | done: Golden Liquid and liquid-spec |
| [6. Extension API](https://github.com/franciscobretal/swift-liquid/issues/5) | done |
| [7. Static analysis](https://github.com/franciscobretal/swift-liquid/issues/6) | done |
| [8. Hardening](https://github.com/franciscobretal/swift-liquid/issues/7) | done: coverage-guided fuzzing, sanitizers, limit torture tests and a security review |
| [9. Performance](https://github.com/franciscobretal/swift-liquid/issues/8) | done: benchmarks, the regression guard, a comparison with the other engines and a profiling pass |
| [10. 0.1 release](https://github.com/franciscobretal/swift-liquid/issues/9) | done: the documentation published, and 0.1.0 as the first tagged release |

Every milestone to 0.1 is complete. Next: the `self` object ([#20](https://github.com/franciscobretal/swift-liquid/issues/20)), and whatever the [issues](https://github.com/franciscobretal/swift-liquid/issues) of the first users ask for.

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first; [ARCHITECTURE.md](ARCHITECTURE.md) has the rules every review checks.

## Security

A template that crashes the process, gets past a limit, or reads data it should not is a vulnerability. Report it privately as described in [SECURITY.md](SECURITY.md), never in a public issue.

The threat model, what the library defends against and what stays the host's job, is in the [Security](https://franciscobretal.com/swift-liquid/documentation/liquid/security) article of the documentation. The parser, renderer, JSON reader, analysis and filters are fuzzed with libFuzzer (`scripts/fuzz`), and the tests run under the address and undefined-behaviour sanitizers, and under the thread sanitizer except for the suites that time renders.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
