# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/). Before 1.0, a minor version may change the public API.

## [Unreleased]

## [0.3.0] - 2026-12-20

An observer of the partials a render enters, and a way for a custom tag to read a variable without the globals. Nothing that compiles against 0.2.0 stops compiling.

### Added

- **An observer of the partials a render enters.** `RenderOptions.observer` takes a `RenderObserver`, which the render tells each time it enters a partial and each time it leaves one, whether `render`, `include` or a custom tag's `RenderContext.renderPartial(named:with:)` entered it, with the name of the partial's template. The calls nest as the partials do, and a partial that throws or that the deadline stops is still left, so a host can time each partial or trace the tree of partials a render drew, a failed render's included. A render without an observer does what it did.

- **Reading a variable without the globals.** `RenderContext.scopedVariable(named:)` returns a variable as the template's own scopes hold it: an assigned or captured variable, a loop variable, a counter or, in a partial that `render` entered, an argument the tag passed. It returns `nil` when only a global of that name exists, so a tag that declares what its partial accepts can tell an argument the caller left out from a global of the same name.

## [0.2.0] - 2026-12-12

The `self` object, three additions to the extension API, and analysis that stops at its deadline and runs 10 to 35 times faster. No source that compiles against 0.1.0 stops compiling, except an unapplied reference to `Environment.init` with every argument label, described under *Changed*.

### Added

- **`self`**, as in Shopify Liquid 5.13: the scope as an object, so a template reads a variable whose name it computes, as `{{ self[name].title }}`. A key reads the variable of that name where `self` was read, as the scope stands at that moment; `render` gives its partial a `self` of its own, a `self` passed into a partial keeps reading its caller's scope, and `include` shares the caller's. A variable, counter or global named `self` hides it. Reads through it are scored as variable reads, and analysis lists them under the variable they reach. All 31 liquid-spec runs that use `self` now pass: 2,740 of the 2,754 that apply ([#20](https://github.com/franciscobretal/swift-liquid/issues/20)).
- **Blocks that keep their body as written.** A `LiquidBlock` whose `bodyIsVerbatim` is `true` has its body read as `raw` reads its own: it ends at the first end tag, in linear time, and its tags and outputs are text. The block reads it as `TagParser.verbatimBody`, and `TagParser.body` holds it as text, which analysis treats as text ([#22](https://github.com/franciscobretal/swift-liquid/issues/22)).
- **Partials rendered by custom tags.** `RenderContext.renderPartial(named:with:)` renders a partial from the environment's `PartialSource` as `{% render %}` does: in an isolated scope, through the render's partial cache, and counted against the partial depth, nesting, render score and output limits. `NodeAnalysis.renderPartial(named:arguments:variables:)` lists it in the analysis and follows it, and `LiquidExpression.literalValue` tells a tag, when it parses, whether an expression is a literal such as a partial's quoted name ([#23](https://github.com/franciscobretal/swift-liquid/issues/23)).
- **One tag type under several names.** `Environment(tags:)` also takes a dictionary of tags by name, as Ruby's `register_tag` does; `TagParser.name` gives the name in use, a block is closed by `end` and that name, and the name rules apply to every name ([#24](https://github.com/franciscobretal/swift-liquid/issues/24)).

### Changed

- **`Environment.init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)` is now overloaded** on the type of `tags`. Every call compiles as before, but an unapplied reference to the initialiser, such as passing `Environment.init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)` as a function value, is now ambiguous between the two overloads and needs its type written out.
- **`TemplateAnalysis.problems` can be non-empty when partials are not followed.** It used to be documented as always empty then; it now ends with where analysis stopped if it ran past `maxRenderDuration`, as the new case `AnalysisProblem.Kind.stopped(LimitKind)`. A `switch` over `AnalysisProblem.Kind` already needs a `default` branch, since the enum is open to new cases in 0.x releases.
- **Analysis is 10 to 35 times faster.** Telling an analysis's entries apart reflected on each of them with `dump`, about 280,000 instructions per entry and nine tenths of analysis's time. Each entry now writes its own key, with its location's template named by a number rather than copied, so a partial with a very long name no longer multiplies the memory analysis takes: analysing the `large-template` benchmark went from 113 ms to 11 ms, and `output-heavy` from 118 ms to 7.4 ms. The benchmarks measure analysis too, as `<workload>.analyze`.

### Fixed

- **Analysis stops at the deadline.** `maxRenderDuration` only stopped analysis from following more partials: the walk of the template itself, and of a partial already entered, went on to its end, so a template of 30,000 partial tags took 7 to 10 s to analyse, past the 5 s default. Analysis now stops at the first node it reaches after reading that the deadline has passed, in the template or a partial, and reports that node as the last problem, of kind `.stopped(.deadline)` with no `partialName`, listed even when 100 other problems fill the list. The clock is read when analysis starts and every 1,024 points after, so it ends within milliseconds of the deadline ([#32](https://github.com/franciscobretal/swift-liquid/issues/32)).

## [0.1.0] - 2026-12-11

The first release: a Liquid template engine for Swift that follows Shopify Liquid 5 and is bounded for templates the application did not write. One module, `Liquid`, with no dependencies, for Swift 6.0 and later on Linux, macOS, iOS, tvOS and watchOS.

### Added

- **Parsing and rendering.** `Environment.parse` turns source into an immutable, `Sendable` `Template`, and `Template.render` runs it, synchronously, from any number of tasks at once. Every standard tag and expression of Shopify Liquid 5 is implemented, with Shopify's scoping and whitespace control.
- **The 61 standard filters**, with Shopify's arguments, results and error messages. `date` implements Ruby's strftime directives without Foundation or a time zone database: it reads the render's moment and UTC offset from `RenderOptions`.
- **Syntax modes.** `.strict` (the default) rejects malformed markup and unknown filters when a template is parsed; `.warn` recovers as Shopify's lax parser does and records up to 100 warnings; `.lax` recovers silently.
- **Errors with locations.** Every `LiquidError` has a kind, a message and a location (template name, line, column, byte offset), with Shopify's wording where Shopify reports the same problem.
- **Values.** `LiquidValue` is built from Swift literals, is `Decodable`, and is read from JSON by `LiquidValue(json:)`, which keeps each object's keys in document order, as Ruby's hashes do. `LiquidDrop` exposes the application's own objects key by key.
- **Partials.** `{% render %}` and `{% include %}` load from a `PartialSource` the application supplies; `allowsInclude: false` turns `include` off.
- **HTML escaping.** `outputEscaping: .html` (the default) escapes every `{{ }}` output; `.safe` values and the escaping filters are not escaped twice.
- **The extension API.** Custom filters (`Filter`), tags (`LiquidTag`) and blocks with clauses (`LiquidBlock`), read with the same `TagParser` the standard tags use and rendered through a `RenderContext` that holds them to the render's limits. Per-render values reach them through `RenderOptions.registers`.
- **Template analysis.** `Template.analyze(followingPartials:)` lists the variables a template reads, global or certainly local, and the filters, tags and partials it uses, without rendering it. `Template.walk` shows the syntax tree to a `TemplateVisitor`.
- **Documentation.** A DocC catalog with an article for each part of the library, published at <https://franciscobretal.com/swift-liquid/documentation/liquid/>. Every Swift sample in the README, the articles and the documentation comments is compiled and checked by a test.

### Security

- **Every limit is on by default**, and each is checked before the work it bounds: source size, parse depth, partial depth, loop iterations, render score (work done), output size, memory built by `assign`, `capture` and filters, and render duration (5 seconds). Breaching one throws `LiquidError` with `.limitExceeded`, naming the limit and where the template reached it.
- **No crash paths.** The library has no forced unwraps, `try!`, `fatalError`, `precondition` or unsafe APIs. Integer arithmetic on template input is checked, recursion is bounded so that parsing and rendering fit a 512 KiB thread stack in release builds, and no regular expression is built from input.
- **No number stops the process.** Decimal text becomes a `Double` by the library's own exact arithmetic, in JSON documents, number literals and strings that filters read as numbers, never by the standard library or the C library: Swift 6.4's `Double(_:)` and the `strtod` of recent Apple systems fail an assertion on certain numbers of 58 or more digits, such as `91927340558240285007004110733404101097619521.58290435269632`. Every number is rounded to the nearest `Double`, as before. `JSONDecoder` still reads numbers with Foundation's parser, so read JSON you did not produce with [`LiquidValue(json:)`](https://franciscobretal.com/swift-liquid/documentation/liquid/workingwithvalues).
- **Two defaults fail safe** and differ from Shopify on purpose: strict parsing and HTML escaping. `Environment(syntax: .lax, outputEscaping: .none)` gives Shopify's behaviour.
- **Tested as hostile input.** Coverage-guided libFuzzer harnesses for the parser, the renderer, the JSON reader, analysis and every filter; torture tests that breach every limit within a fixed time; and the test suite under the address, thread and undefined-behaviour sanitizers. The threat model is in the *Security* article, and [SECURITY.md](https://github.com/franciscobretal/swift-liquid/blob/v0.1.0/SECURITY.md) says how to report a vulnerability.

### Performance

- Templates are parsed once and rendered many times: filters are resolved when a template is parsed, names are compared by their bytes, and output is appended to one counted buffer.
- A separate `Benchmarks/` package measures parse and render time and allocations on eleven realistic workloads and a JSON decode. CI holds allocation counts to a stored baseline and compares render and parse time with the base branch.
- [`Benchmarks/README.md`](https://github.com/franciscobretal/swift-liquid/blob/v0.1.0/Benchmarks/README.md#results) compares the library with the other Liquid engines for Swift on the same workloads.

### Compatibility

- **Shopify Liquid 5** is the target, measured by two vendored suites that render every case with Shopify's behaviour: all 1,132 [Golden Liquid](https://github.com/jg-rp/golden-liquid) cases that apply pass, and 2,709 of the 2,754 runs of Shopify's [liquid-spec](https://github.com/Shopify/liquid-spec) that apply.
- Every case that does not pass is listed with its reason in [`skip-list.json`](https://github.com/franciscobretal/swift-liquid/blob/v0.1.0/Tests/ConformanceTests/Resources/skip-list.json): 31 for the `self` object, which is not implemented ([#20](https://github.com/franciscobretal/swift-liquid/issues/20)), 9 for an unknown filter, which strict mode rejects on purpose, and 5 others. The *Shopify Compatibility* and *Filters* articles describe each deliberate difference.

[Unreleased]: https://github.com/franciscobretal/swift-liquid/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/franciscobretal/swift-liquid/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/franciscobretal/swift-liquid/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/franciscobretal/swift-liquid/releases/tag/v0.1.0
