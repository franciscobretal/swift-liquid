# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/). Before 1.0, a minor version may change the public API.

## [Unreleased]

### Changed

- **Breaking:** `LiquidTag.parse(markup:location:environment:)` is replaced by `LiquidTag.parse(_ parser: inout TagParser)`, which reads the markup through the parser and returns the node, and `LiquidNode` now requires `render(into: inout RenderContext)`. A custom tag written for the earlier placeholder must adopt both.
- `render … with` and `render … for` set the variable the value is bound to even when the value is nil, rather than letting the partial read a global of that name, and `render … for` a value that is not a collection sets `forloop` to nil, as Shopify does.
- Each argument passed to a filter adds a point to the render score, so a filter call with many arguments counts against `maxRenderScore`.

### Added

- The architecture, contribution rules, security policy and continuous integration.
- Parsing: the lexer and parser for every standard tag in strict, warn and lax modes, with errors and warnings located by line and column, linear time on hostile input, and a JSON nesting cap for `LiquidValue` decoding.
- The standard filters: all 61 of Shopify Liquid 5, with Shopify's arguments, results and error messages; every value they build checked against `maxAssignBytes` before it is allocated; checked integer and exact decimal arithmetic; HTML-safe results from the escaping filters; and a `date` filter with Ruby's strftime directives that needs no Foundation or time zone database and reads the render's moment and UTC offset from `FilterContext`. Under HTML escaping, filters never let plain text out unescaped and never escape safe HTML twice; `FilterContext` gains `outputEscaping` for that. Filters share the renderer's value semantics: one `to_s`, one Ruby inspection, one equality, one cost model. A DocC article, *Filters*, documents each one.
- Conformance: the Golden Liquid suite rendered, not only parsed, with each case's data and partials and Shopify's behaviour; every case passes; the two for Shopify's stricter mode (5.11) are not run; and the skip list records the stage at which a listed case fails.
- Conformance: Shopify's liquid-spec, converted to JSON at a pinned commit by `scripts/convert-liquid-spec` and run alongside Golden Liquid with Swift versions of its portable test objects; cases that need Ruby's own test objects or data JSON cannot hold, inline errors, strict2 or Shopify's platform are left out by category, and each case that runs and fails is in the skip list with its reason.
- Reading JSON in document order: `LiquidValue(json:maxDepth:)` reads RFC 8259 JSON from UTF-8 bytes or a `String` and keeps every object's keys in the order the document writes them, as Ruby's hashes do, so `for` loops over objects, `first` and printed objects match Shopify's output. Numbers and repeated keys follow Ruby's `JSON.parse`; the grammar is strict RFC 8259. It never recurses, takes linear time, caps nesting at `maxDepth`, and throws only `LiquidJSONError`, with the byte offset, line and column of a problem.
- `LiquidValue.maxSafeDecodingDepth` (128): a ceiling on the nesting of JSON read or decoded. A host may lower the cap; a higher one, including `userInfo.liquidMaxDecodingDepth`, is lowered to it.
- The extension API: custom tags (`LiquidTag`) and blocks with clauses (`LiquidBlock`), parsed on the parser's explicit stack with a public `TagParser` that follows the syntax modes, the parse depth and the environment's filters, and rendered through a `RenderContext` that counts everything a node does against the render's limits, including `break` and `continue` in loops a block runs (`renderIteration`). Per-render registers come from `RenderOptions.registers` and reach filters through `FilterContext.registers`. Every key read from a drop, by a template or inside a standard filter, scores a point. Custom tag names are checked when the environment is created. A DocC article, *Extending*, documents it.
- Benchmarks: a separate `Benchmarks/` package measuring parse and render time and allocations on eleven realistic templates and a JSON decode, a CI job that holds allocation counts to a stored baseline and compares time with the base branch, and a comparison with the other Liquid engines for Swift.
- Template analysis: `Template.analyze(followingPartials:)` returns a `TemplateAnalysis` listing every variable the template reads, local only where the template has certainly set it under Shopify's scoping for `assign`, `capture`, loops, counters, `render` and `include` (an assignment in a branch that may not run leaves later reads global), the filters and tags it uses, and every partial with its kind, name, binding, alias and arguments as `ExpressionSummary` values. Following partials loads them through the `PartialSource` and analyses them in the scope they render in, ending cycles and skipping an `include` rendering would refuse, bounded as rendering is by `maxPartialDepth`, the nesting bound, `maxRenderScore` and `maxRenderDuration`, and lists what it could not follow as `AnalysisProblem` values instead of throwing. `Template.walk(_:)` runs a `TemplateVisitor` over `SyntaxNode` values, a public view of the internal syntax tree. Custom tags take part with no work from the host, and `LiquidNode.analyze(into:)`, which has a default, lets a node add the variables it assigns or renders a body with through `NodeAnalysis`. A DocC article, *Analysis*, documents it.
- Documentation: a README covering what works today and what is planned, a DocC catalog with articles on getting started, values, limits, syntax modes, errors and Shopify compatibility, and a `DocumentationTests` target that compiles every sample and fails when one has no test. CI uploads the built documentation as an artifact.

### Fixed

- A `raw` or `doc` body ends at `{{% endraw %}`, as in Shopify.
- `tablerow` accepts a `range` attribute and ignores it, as Shopify does.
- Strict mode reads `cycle`, `tablerow`, `include` and `render` with Shopify's lax expressions, as Shopify's strict mode does; warn mode records what the strict grammar rejects.
- In lax mode, an unknown comparison operator such as `=` is an error only when the comparison is evaluated, after both sides, as in Shopify. Markup the strict grammar accepts, such as `a ==b`, still reads as the strict grammar reads it; see the deliberate differences.
- In lax mode, filters are split as Shopify's `FilterParser` splits them, so a quote that never closes ends a filter.
- `size` on an integer is 8, as with the `size` filter.
- `divided_by` with a float gives `Infinity`, `-Infinity` or `NaN` for a zero divisor, as Shopify's `BigDecimal` division does; two integers still fail with `divided by 0`.
