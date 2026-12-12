# swift-liquid — architecture

swift-liquid is a Liquid template engine for Swift. It is written for one hard case: **rendering templates that the host did not write, in a long-running process that may be rendering many other templates at the same time.** Three properties follow from that case and are not negotiable:

1. **Bounded.** No template can run longer, nest deeper, allocate more or write more than the host allows. Every limit is on by default.
2. **Inspectable.** A host can ask what a template reads and what it renders before running it, and validate it against its own rules.
3. **Fast.** Templates are parsed once and rendered many times, concurrently, from immutable values.

Compatibility target: **Shopify Liquid 5**, measured by the Golden Liquid suite and Shopify's liquid-spec. A deviation is a bug unless it is listed, with its reason, in the conformance skip list.

## Shape

```mermaid
flowchart LR
    src["source String"] --> lexer["Lexer"]
    lexer -->|"[Token]"| parser["Parser"]
    parser -->|"AST (immutable, Sendable)"| template["Template"]
    template --> renderer["Renderer"]
    ctx["globals: [String: LiquidValue]"] --> renderer
    renderer --> out["String"]
    template --> analysis["Analyzer"]
    analysis --> report["TemplateAnalysis"]
    env["Environment<br/>(tags, filters, limits, options)"] -.-> parser
    env -.-> renderer
```

One SwiftPM product, `Liquid`, one module, **no dependencies**. A single module keeps the hot path inside one optimisation unit and the public surface deliberate. Folders inside it:

| Folder | Holds |
|---|---|
| `Values/` | `LiquidValue`, `LiquidDrop`, truthiness, equality, comparison, conversion to output |
| `Syntax/` | `TemplateLocation`, `Token`, `Lexer`, `Parser`, `Expression`, `Node` (the AST, internal; analysis shows it through `SyntaxNode`) |
| `Runtime/` | `Environment`, `Template`, `Renderer`, `RenderState` (scopes, counters), `OutputBuffer`, `LiquidLimits`, `LiquidError` |
| `Tags/` | Each standard tag: its parsing and its rendering, one file per tag |
| `Filters/` | Standard filters by group: `StringFilters`, `ArrayFilters`, `MathFilters`, `HTMLFilters`, `URLFilters`, `DateFilters` |
| `Extensions/` | The public protocols for custom tags, blocks, filters and partial sources |
| `Analysis/` | `TemplateAnalysis`, the analyzer, the syntax walker and the public visitor (`TemplateVisitor`, `SyntaxNode`) |

Tests: `Tests/LiquidTests` (unit, per component) and `Tests/ConformanceTests` (Golden Liquid and Shopify's liquid-spec, vendored at pinned commits with their licences, liquid-spec converted to JSON by `scripts/convert-liquid-spec`, and a `skip-list.json` of named cases and reasons). Benchmarks live in a separate package under `Benchmarks/` so the library itself never gains a dependency.

## Public API

```swift
let environment = Environment(
    limits: .default,                 // every limit on
    syntax: .strict,                  // .lax | .warn | .strict — Shopify's default is lax
    undefined: .lenient,              // .lenient (renders nothing) | .strict (throws)
    outputEscaping: .html,            // .none | .html — Shopify never escapes; see "Escaping"
    filters: [myFilter],              // added to the standard set
    tags: [MyTag.self, MyBlock.self], // custom tags and blocks, added to the standard set
    partials: mySource                // any PartialSource
)

let template = try environment.parse(source, name: "templates/article")   // Template: Sendable, immutable
let html = try template.render(["article": articleValue, "blog": blogValue]) // synchronous
let report = template.analyze(followingPartials: true)                  // TemplateAnalysis
```

- `Environment` is an immutable `Sendable` struct. Hosts build one per configuration and share it.
- **Two defaults differ from Shopify, on purpose:** `syntax: .strict` (Shopify parses lax) and `outputEscaping: .html` (Shopify never escapes). Both fail safe for a host that renders templates it did not write. Shopify's behaviour is one line away: `Environment(syntax: .lax, outputEscaping: .none)`.
- An environment that registers custom tags is built with the throwing initialiser: a tag that reuses a standard tag's name, or another custom tag's, is an `.argument` error rather than a silent override. Tags are registered under their own `name`, or, passed as a dictionary, under the names the host gives them, so one type can serve several names as with Ruby's `register_tag`; the rules apply to every name. The same holds for a custom block's end tag (`end` + name) and its clauses, which may reuse only the standard clauses `else`, `elsif` and `when`. Filters are different on purpose: a host filter with a standard filter's name replaces it, as Shopify allows, and of two host filters with one name the last wins.
- `Template.warnings` holds the first 100 problems `.warn` mode recovered from, each with its location; `omittedWarningCount` counts the rest, so a hostile template cannot make the parser store one per tag.
- `Template` is an immutable `Sendable` value holding the AST. Rendering never mutates it, so one template renders on any number of threads at once.
- **Rendering is synchronous.** The host loads all data before it renders. There is no async I/O inside a render, which is what makes the deadline, the counters and the output size exact.
- `render` has an overload taking per-render overrides (`RenderOptions`: `limits`, a `deadline`, the `now` and `utcOffset` filters read from their `FilterContext`, and `registers`, values of type `any Sendable` for the host's custom tags and filters), and one that writes into a caller-supplied `OutputBuffer`.

## Values

```swift
public enum LiquidValue: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case safe(String)             // HTML already safe to emit; never escaped again
    case array([LiquidValue])
    case object(LiquidObject)     // insertion-ordered String-keyed map
    case range(LiquidRange)       // iterated lazily, never materialised
    case drop(AnyLiquidDrop)      // host object resolved key by key
}
```

- `LiquidValue(json:maxDepth:)` reads JSON from UTF-8 bytes without Foundation and without the standard library's number parser, keeping each object's keys in document order as Ruby's hashes do, which `for` over an object, `first` and inspected output depend on. Numbers (`1` an `Int`, `1.0` a `Double`) and repeated keys (first position, last value) follow Ruby's `JSON.parse`; the grammar is strict RFC 8259, stricter than Ruby's gem. It keeps open containers on an explicit stack rather than recursing, checks `maxDepth` before each push, and throws `LiquidJSONError` with a byte offset, line and column.
- `LiquidValue` is also `Decodable`, so a host can pass JSON through `JSONDecoder` at its edge (the library itself does not import Foundation for this); `JSONDecoder` does not keep key order. Decoding nests one call per level, so arrays and objects deeper than `LiquidValue.defaultMaxDecodingDepth` (128) fail with `DecodingError.dataCorrupted`; a host lowers the cap with `decoder.userInfo.liquidMaxDecodingDepth`.
- `LiquidValue.maxSafeDecodingDepth` (128) is a ceiling on both, not a default: freeing, comparing, hashing and rendering a value recurse once per level, so a host may lower the cap but a higher one is lowered to it. At 128 levels all of them, and decoding, fit a 512 KiB thread stack in debug builds.
- `LiquidRange` rather than `ClosedRange<Int>`: Liquid allows a range whose lower bound is above its upper bound (it iterates nothing), which `ClosedRange` traps on.
- `empty` and `blank` are **expression literals**, not values: they only exist as the right side of a comparison.
- Liquid truthiness: only `null` and `bool(false)` are falsy.
- `LiquidDrop` is a synchronous protocol (`func value(for key: String) -> LiquidValue?`, plus optional `size`, iteration and `toLiquid`), boxed in `AnyLiquidDrop` so `LiquidValue` stays `Hashable` and `Sendable`. Every key a template reads from a drop scores a point, and what a drop returns is bounded as any other value is.
- Integer arithmetic is **checked**: overflow is a render error, never a trap. Division and modulo by zero are render errors.

## Syntax

- The **lexer** splits source into text, `{{ … }}` output and `{% … %}` tag tokens, applies whitespace control (`{{-`, `-}}`, `{%-`, `-%}`), and passes `raw` and `comment` bodies through verbatim, ending them where Shopify's tokenizer does, as it does the body of a custom block whose `bodyIsVerbatim` is `true`, ended at its first end tag as `raw` is. It hands tokens to the parser one at a time rather than building a token array.
- Every token carries only its **byte offset**. Line and column are worked out only when something is reported (an error, a warning, a custom tag's location), from a line table built on first use, so a template that parses cleanly never pays for them. The reported `TemplateLocation` holds the template name, line, column and offset.
- The **parser** keeps open blocks on an **explicit stack** and never recurses into a block body; it checks `limits.maxParseDepth` before each push. Expressions are recursive descent and check the same limit before each nested call. Freeing a parsed tree still recurses once per level, so `maxParseDepth` is clamped to `LiquidLimits.maxSafeParseDepth` (128), at which parsing and freeing fit a 512 KiB stack in debug builds with blocks and expressions both at the limit. Expressions use a small precedence parser: `or`/`and` (right associative, as in Shopify), comparisons, `contains`, ranges `(a..b)`, literals, paths (`a.b[c]["d"].size`), and filter chains with positional and keyword arguments.
- `.lax` and `.warn` recover from markup the strict grammar rejects with byte-level equivalents of Shopify's lax regexes, which are searched in linear time. `case`, `when`, `assign`, `capture`, `cycle`, `tablerow`, `include` and `render` are read with those regexes in every mode, because Shopify reads them that way in strict mode too (warn mode records what the strict grammar rejects).
- **Filters are resolved at parse time.** The AST stores the filter itself, not its name, so rendering never looks a filter up. An unknown filter is a syntax error in `.strict`, and renders the input unchanged in `.lax`, as Shopify does.
- A filter is a function `(input, FilterArguments, FilterContext) throws -> LiquidValue`. A standard filter that reads drops, as `map` and `where` do, charges each read as it happens against the score and deadline the renderer hands it, so it stops mid-call. The `FilterContext` carries the render's effective limits, so a filter checks a value sized by its input against `maxAssignBytes` before it allocates, and the render's `now` and UTC offset, so date filters never read the system clock or a time zone database. A filter that needs none of it is written with the two-parameter initialiser.
- The AST is a tree of `Node` values: an enum with one case per standard tag and `.custom(CustomNode)` for extension tags and blocks, which holds the host's `any LiquidNode` and the tag's offset. Standard tags are enum cases rather than protocol conformances because the switch is cheaper on the hot path; cases with large payloads are `indirect`, so a node is at most 64 bytes. Comments and `doc` leave no node.
- Extension tags read their markup with the public `TagParser`, a cursor over the same expression grammar, lax recovery and filter resolution the standard tags use: `parseExpression`, `parseFilteredExpressionToEnd`, `parseConditionToEnd`, `parseKeywordArgument`, `parseWord`, `consume`, `expectEnd` and `warn`. The `parse…ToEnd` reads and `parseExpression` move the cursor forward or throw; `consume`, `parseWord` and `parseKeywordArgument` read nothing when what they look for is not next, so a host loop must read or throw on each turn. One that does not is ended: `isAtEnd` answers `true` after 16 answers in a row at one position, and `expectEnd` reports what is left. Outside strict mode, `parseExpression` remembers where the strict grammar last failed and reads up to there the lax way at once, so a markup of many expressions is read in linear time. What it returns (`LiquidExpression`, `LiquidBody`) is opaque, so the AST stays internal. A custom block (`LiquidBlock`) is pushed on the parser's stack like a standard block, its body divided at the clauses it declares, and the host's `parse` runs when the end tag is reached, with the opening markup, the body and the clauses. The `CustomNode` also keeps every expression the tag's parsers handed out and its bodies, so analysis can see inside a node whose type it does not know. A custom block is blank, letting an enclosing block drop whitespace, when all its bodies are, as Ruby's `Block#blank?`; a custom tag never is.
- The AST stays **internal** (`package` access, for the library's own test targets), so its shape can change without a breaking release. Hosts see it through analysis's public view, `SyntaxNode`, whose enumerations may gain cases.

## Rendering

- A tree-walking interpreter over the AST, writing UTF-8 into an `OutputBuffer`. The buffer counts bytes as it goes, so the output limit is exact and cheap.
- `RenderState` holds the scope stack, the counters (render score, loop iterations, assign bytes, partial depth), the `cycle`/`increment` registers and the deadline. It is created per render and never shared.
- The `Renderer` is a struct that its functions pass along `inout`, not a class: a class's stored state is checked for exclusive access at run time on every read and write, and the counters are touched on every node. It is never copied. A custom node's `RenderContext` cannot hold an `inout` reference, so while the node renders the renderer is moved to a `RenderHost`, a class the context reaches it through, and moved back when the node returns; the hosts are kept and reused, one per level custom nodes nest to. Every function of the renderer is `mutating`, since a debug build copies the struct onto the stack to call one that is not.
- A name the template spells (a variable, a key after a dot, a loop variable) is parsed into a `Name`, which records whether it is ASCII; a `LiquidObject` records whether its keys are. Two ASCII strings are equal only when their bytes are, so those are compared with `String`'s own comparison and nothing else; any other pair is compared byte by byte. A `for` or `tablerow` scope keeps its loop variable in a slot of its own, so iterating hashes nothing.
- Recursion is bounded by a nesting count: every block body adds one level, a custom block's body two, every partial three (whether `render` or a custom tag renders it), and a render fails with `.limitExceeded(.partialDepth)` past `maxSafeParseDepth + 32` levels, so partials cannot multiply the parse-depth bound into a stack overflow.
- `break` and `continue` are a returned control-flow signal, not thrown errors: throwing is for failures only. A custom node sees one as `RenderContext.interrupt`, which `renderIteration` consumes for a node that loops, and which otherwise reaches the enclosing loop.
- A custom node renders through a `RenderContext`, a non-copyable view of the renderer that exists only during `LiquidNode.render(into:)`. Every operation scores at least a point, `render` and `capture` even when an interrupt keeps them from rendering anything; `write` goes through the counted output, `assign` and `capture` through the assign budget, `countIteration` through the loop budget, and each body a node renders takes two levels of nesting, its own and one for the host's frames. `renderPartial` renders a partial as `render` does, isolated and through the render's partial cache, charged and nested exactly as `render` is. The first error an operation throws fails the render even if the node catches it, because the renderer's state is not unwound for a node that carries on. Registers (`RenderOptions.registers`, then what tags set) are copied into a `render` partial and restored after it.
- Scope rules follow Shopify: `assign` and `capture` write to the template's outermost scope; `for` and `tablerow` push a scope for the loop variable and `forloop`; `render` starts an **isolated** scope holding only its arguments and the environment's globals; `include` shares the caller's scope (and is disabled by `Environment.allowsInclude`, since Shopify deprecates it).
- `self` is Shopify's `SelfDrop`: when no variable, counter or global (but a nil one) holds the name, it is the scope's `SelfDrop`, an empty internal drop made the first time the scope reads `self` and kept in `RenderState` while the scope lasts, so `self == self`. The renderer answers a key read from it with the same `find` a variable read uses, so it is scored as one; as in Ruby, where a path step asks `key?` first, the key `self` gives the object only when a global of nil holds `self`, and otherwise reads what holds it or nothing. `render` sets the caller's `SelfDrop` aside with its frames and counters (in `outerScopes`, only when the caller made one, so a render that never reads `self` keeps no more state) and starts the partial without one; a key read from an outer `SelfDrop` finds its scope there. A standard filter that reads properties (`map`, `where` and the like, flagged `readsProperties` when they are built) reads a `SelfDrop`'s from a `SelfScopes`, a struct of references to the scopes, globals and loops, which the renderer binds as a task-local value around that call only, and only in a render that has a `SelfDrop`, when the call names a property and its input is a drop or an array holding a drop or an array (which the filter flattens); every other filter call, and every call in a render without one, is the same single branch it was, and `FilterContext` is unchanged. Each render starts with no `SelfScopes` bound, so a render that host code starts from inside another render's filter call (a drop's, say) never reads the outer render's variables. To any other code, a host filter's included, a `SelfDrop` reads nothing.
- Partials come from `PartialSource`, a synchronous protocol returning a parsed `Template` or source for a name. The engine keeps no cache and no mutable shared state: caching parsed partials is the host's job, which keeps the engine lock-free.

## Limits

Every limit has a safe default and is checked where the work happens, never after the fact:

| Limit | Default | Checked |
|---|---|---|
| `maxSourceBytes` | 1 MiB | before lexing |
| `maxParseDepth` | 100, at most 128 | before each nested block or expression |
| `maxPartialDepth` | 32 | on entering `render`/`include`, before the partial is loaded; a partial may render itself, as in Shopify |
| `maxLoopIterations` | 1,000,000 | per iteration, total across the render |
| `maxRenderScore` | 10,000,000 | one point per node evaluated, loop iteration, comparison, `when` value, filter call, drop key read and custom-tag context operation (Ruby's `render_score`), plus one per 32 bytes of text written, compared, searched or measured, per byte of partial source parsed, per element an array filter walks, per step of a variable path, per partial argument bound and per scope a variable read searches past the first two (a key read through `self` is such a read, plus a drop key read, and one per partial scope it passes to find its own); 16 per partial entered; a `forloop` read one per field of it and of each `parentloop` it carries; a collection read as text (Ruby's inspection, written a character at a time), by a filter or by output, one per value visited and one per 4 bytes written; a name from the template (variable, counter, loop variable, partial, argument, `as` alias), an object key read and the key of a `cycle` or `for` position one per 32 bytes each time it is hashed; a string read as a number is read no further than 128 bytes, and one read as a float of more than 19 digits one per 4 bytes of it, before the division that reads it; filters that do more than read text score that work too (`date` directives and padding, float arithmetic and floats written as text, case mapping, Base64 decoding, `strip_html`). A whole render's score takes about 1.5 s of a release build |
| `maxOutputBytes` | 8 MiB | on every write |
| `maxAssignBytes` | 8 MiB | a running total of every `assign`/`capture` in the render, with no credit on overwrite; each string or array a filter builds on its own |
| `maxRenderDuration` | 5 seconds, the backstop for what the score does not see or undercounts (partial sources, drops, filters of its own); it bounds analysis too | when the render score crosses each multiple of 1,024, every 64 loop iterations, after each `PartialSource` call, and each 1,024 points of work inside a standard filter, against `ContinuousClock` |

Breaching a limit throws `LiquidError` with `.limitExceeded(LimitKind)`, the template name and the location reached. The host decides what to do with it.

The renderer's `render(_ node:)` switches on the node's kind and hands each kind to its own non-inlined function, which binds the payload; so the function every nested level passes through keeps a small frame (under 500 bytes in a debug build), and the worst case at the nesting bound measures about 670 KiB of stack in debug and 240 KiB in release, under the 1 MiB and 512 KiB the documentation promises.

## Escaping

Shopify Liquid never escapes output, because a merchant's own data is trusted. A host whose templates and data come from different sources cannot assume that. `outputEscaping: .html` escapes every `{{ }}` output unless the value is `.safe`, which the host uses for HTML it has already sanitised, and which `escape`, `escape_once`, `raw`-style filters and the engine's own HTML-producing filters return. `.none` gives exact Shopify behaviour and is what the conformance suite runs under.

## Analysis

`template.analyze(followingPartials:)` returns a `TemplateAnalysis`, without rendering and without throwing:

- **variables**: every path read (`article.title`, `settings.colors.primary`, `pages[…].title`), as a `VariableLookup` of `PathComponent`s (`.key`, `.index`, `.dynamic` for a key computed when rendering, whose own reads are listed separately), each located at the tag, clause or output that reads it and marked **local** only when the template has certainly set the variable before the read, whatever the data, and **global** otherwise, so the globals are every read that may reach the host's data. The scoping is the renderer's, with definite assignment on top: `assign` and `capture` write the outermost scope, and a read before the assignment is global; code that may not run (each branch of `if`, `unless` and `case`, each loop body and its `else`, `ifchanged`, an `include`, a custom block's body) only possibly assigns, so after a branching tag a name is set only if every branch, `else` included, sets it, and after the others it is not set by them; an assignment after `break` or `continue` in its branch does not count; `for` and `tablerow` make their variable and loop object local in their body only; an `increment` or `decrement` of a name not certainly counted yet reads the global it starts from; `render` starts an isolated scope of its arguments and bound value (and `forloop` for `for`, both set even when nil); `include` pushes a scope onto the caller's, sets its arguments one by one so each sees those before it, sees the caller's variables, and without `with` or `for` reads the variable named like the partial; a lookup whose variable is computed counts as global; a read through `self`, unless the template certainly set `self`, is listed under the variable it reaches (`self.title` as `title`, `self[key]` as a computed variable, `self.self.title` as `self.title`), and `self` read whole or by index as written;
- **filters** and **tags** used, with locations (custom ones included; clauses and comments are not tags);
- **partials**: every `render`/`include`, with its kind, its name (a literal, or `nil` when computed), its `with`/`for` binding, its `as` alias and **its arguments** as `ExpressionSummary` values (kind, filter names, variables read), so a host can check them against a declared schema;
- **problems**: the partials analysis could not follow when following them (not found, the source threw or the partial does not parse, a computed name, an `include` rendering would refuse, a limit), each an `AnalysisProblem` located at the tag, and last, outside the cap of 100, the node where analysis stopped (`.stopped(.deadline)`) if it ran past `maxRenderDuration`. An empty list means the analysis saw the whole template and every partial it can render.

Each entry is listed once, in the order the template reaches it, told apart from the others by a key it writes of everything it holds, each string by its length and bytes (`UniqueKey`), so that text equal only under Unicode canonical equivalence stays apart and no entry is compared by reflection; its own location is written with a number the walker gives each template name, so a long partial name is not copied into every key. Following a partial loads it once per analysis through the environment's `PartialSource`, parses source with the environment, and analyses it where it renders, in the scope it renders in, its entries located under the name it was loaded by. A partial being analysed is not entered again (cycles end), a `render` partial reached again with the same argument names is not analysed again, and an `include` is analysed each time, since its scope differs. An `include` inside a followed `render`, or in an environment that disallows `include`, is not followed and the source is not asked. Following is bounded by the environment's limits as rendering is: partials nest at most `maxPartialDepth` deep, and partials with their blocks no deeper than the renderer's nesting bound (1 per block, 2 per custom body, 4 per partial, 160 in all); every walk step, lookup read, filter and filter argument, partial argument, 32 bytes of text and partial-source call scores a point, as does each byte of a partial's source each time it is followed, and a partial whose cost would pass `maxRenderScore` is neither parsed nor followed; the result keeps at most 100 problems and 10,000 partial references, counting the rest in `omittedProblemCount` and `omittedPartialCount`; nor is any once `maxRenderDuration` has passed, the clock read when analysis starts and every 1 024 points. Within that deadline the template itself is always analysed whole, its size bounded when it is parsed; past it, the walk, of the template or a partial, stops at the next node it enters, which is reported as the last problem, `.stopped(.deadline)` with no partial name, kept even past the cap of 100.

The analyzer drives `SyntaxWalker`, which walks the tree on an explicit stack of frames, partials included, so analysis takes constant native stack whatever the nesting; only the conversion of one expression recurses, within `maxParseDepth`. Scope changes are actions placed among a node's children (push the loop scope before a `for` body, pop it before `else`, assign after a `capture` body, open a choice before branches, close each branch, close the choice as exhaustive or not), which the public walk skips. The analyzer keeps the certainly-assigned names and counters as a state that a choice saves, each branch's end intersects, and the choice's end replaces; inner scope names are counted in a dictionary, so whether a read is global costs constant time. Locations are resolved as the walk reaches them, with one `SourceLocator` per template, which reads the template's string without copying it and remembers a position every 256 bytes.

The public visitor, `template.walk(&visitor)` with a `TemplateVisitor` (`visit` returning `.visitChildren` or `.skipChildren`, then `leave`), shows each node as a `SyntaxNode`: its kind (text, output, tag, clause), name, location, the `ExpressionSummary`s it evaluates, its named `options` (a loop's `limit`/`offset`/`cols`, `cycle`'s group), the `partial` of a `render` or `include`, the variable it names (`variableName`), and for a custom tag the host's `LiquidNode` (`customNode`), whose expressions are split between the tag and its clauses by the markup they were read from. A block's clauses (`elsif`, `else`, `when`, a custom block's own) are child nodes holding their branch. A walk covers one template and knows no scopes.

Custom nodes take part through `LiquidNode.analyze(into: inout NodeAnalysis)`, whose default reads every expression the tag's parsers returned and analyses every body (`analyzeRecordedParts()`), from what the `CustomNode` recorded. A node overrides it to add meaning, `read`, `assign` and `analyze(body, with: names)` in render order; whatever the override leaves out is analysed after it, so it cannot hide part of a template, and parts of other nodes or parts asked for twice are ignored, so it cannot multiply the work either. Each body it analyses is a choice that may not run. A node that renders a partial says so with `renderPartial(named:arguments:variables:)`, which lists a `render` reference at the tag and, when following, enters the partial in an isolated scope of those names between two actions, as the walk enters a `render` partial; a `nil` name, computed when rendering, is reported as a dynamic name. There is no `LiquidNode.children`: a node's bodies all come from its parser and are recorded, so the visitor knows them without the host.

## Rules for the code

These are the rules reviews hold every change to.

**Safety (the engine runs untrusted input):**

- No `!`, `try!`, `as!`, `fatalError`, `precondition` or `unsafe*` APIs anywhere in `Sources/`. A crash takes down every render in the host process.
- No unbounded recursion: every recursive function either checks a depth limit or recurses over a structure whose depth a limit already bounds.
- No unchecked arithmetic on values from templates or data: use the `reportingOverflow` forms and throw.
- No allocation sized by input before it is checked against a limit (`(1..n)` ranges, `times`, `slice`, `truncate`, padding).
- No regular expressions built from template or data input.
- No text becomes a `Double` through the standard library or the C library (`Double(_: String)`, `strtod`, `Scanner`, a formatter): Swift 6.4's parser and the `strtod` of recent Apple systems fail an assertion on certain decimals of 58 or more digits. `DecimalDouble` reads every decimal, from JSON, number literals and strings that filters read, by exact arithmetic: up to 19 digits and a power of ten up to `10^27` by one multiplication or division of machine words, anything else by dividing two `BigNatural`s of at most 769 digits and a decimal exponent within ±1,200 (the quotient's 64 bits are estimated from the highest limbs, never too high and at most four too low, then corrected against the exact remainder), then one rounding to the nearest double, a tie to the even one. `BigNatural` takes its carries from the overflow each step reports, so a mistake there is a wrong digit and never a trap.

**Performance:**

- Nothing is looked up by name during rendering that could be resolved at parse time.
- No existentials, closures or dictionary lookups on the hot path where an enum case or a stored reference will do.
- Strings are appended to the output buffer, never concatenated into temporaries.
- In a hot loop over long text, read the bytes from an array rather than from a `String`'s UTF-8 view, whose every step checks an index: copying them out is one `memcpy`, which text of a few bytes does not pay back. This is guidance for the loops a benchmark shows to matter, not a rule for every read. The output buffer copies a piece longer than a string holds inline (15 bytes on a 64-bit platform) to scratch storage the renderer keeps between writes, after checking that the piece fits unescaped, and appends the escaped text from there without building it as a string first; the `escape` and `url_encode` filters copy text longer than 64 bytes.
- Numbers do not go through text: a float's shortest digits are read from its description into an integer, and an exact decimal that a double can hold becomes one by a single division.
- Every optimisation claim is backed by a benchmark in `Benchmarks/`.

**Clean code:**

- Swift 6 language mode, strict concurrency, **no warnings**.
- Flat functions: guard and return early, at most three levels of nesting, small functions whose names say what they do.
- One type per file. Public API is documented with `///`; internal code is not commented unless the *why* is not obvious.
- Tests use swift-testing (`import Testing`). Every tag and filter has tests for its normal behaviour, its edge cases and its failure modes; every limit has a test that breaches it.

## Testing

The engine's promise is that a template renders correctly or fails cleanly, never anything in between, so the test suite is part of the design and grows with every change. The layers:

| Layer | Where | What it proves |
|---|---|---|
| **Unit** | `Tests/LiquidTests/<Component>/` | Each lexer rule, parser production, value operation, tag, filter and limit, including edge cases and failure modes with their locations |
| **End to end** | `Tests/EndToEndTests/` | Whole templates through the public API only (`Environment` → `parse` → `render` / `analyze`), from fixtures that look like real use: a layout with partials and `render` arguments, loops over data decoded from JSON, escaping of hostile strings, custom tags and filters, a partial cycle, every limit breached by a realistic template, the same `Template` rendered concurrently from many tasks |
| **Conformance** | `Tests/ConformanceTests/` | Golden Liquid and Shopify's liquid-spec, with every skipped case named and explained |
| **Property and fuzz** | `Tests/FuzzTests/`, `Fuzz/` | Random and mutated templates and data never crash, never exceed a limit without throwing it, and parse to the same result twice. `Tests/FuzzTests` runs seeded properties with every `swift test`; `Fuzz/` is a separate package of coverage-guided libFuzzer harnesses (parser in each mode, parse and render with hostile data and partials under tight limits, the JSON reader, analysis that follows partials, every standard filter), built with the address sanitizer by `scripts/fuzz`, run briefly on every pull request and for longer nightly, each finding kept in `Fuzz/Corpus` and replayed by `swift test --package-path Fuzz` |
| **Limit torture** | `Tests/LiquidTests/Limits/` | Every limit at its default, met and passed by one; templates and data built to multiply work (nested loops, partial fan-out, doubling captures, growing filters, deep JSON, self-containing drops, huge `cycle` and `tablerow` argument lists, every filter on a million elements) fail with the documented error within a fixed time |
| **Sanitizers** | CI | The whole suite under the address, thread and undefined-behaviour sanitizers |
| **Performance** | `Benchmarks/` | Parse and render times and allocations, compared with a stored baseline |
| **Documentation** | `Tests/DocumentationTests/` | Every Swift sample in the README, the DocC articles and the `///` comments compiles and does what the text says |

**Coverage is measured and held:** `swift test --enable-code-coverage`, reported by `scripts/coverage`. The target is **at least 95 % of lines and 90 % of regions** in `Sources/` (Swift's coverage has no branch counters; a region is each side of a condition, each operand of a short-circuit, each `guard` exit), and CI fails when either drops below the recorded floor. Code that cannot be reached by a test is a sign it should not exist. Coverage is a floor, not the goal: a change is tested when its behaviour, edges and failures are, whatever the percentage says.

## Milestones to 0.1

All ten are complete; 0.1.0 is the first tagged release. `CHANGELOG.md` records what it holds.

1. **Foundation**: package, values, errors, locations, limits, lexer.
2. **Parser and AST**: every standard tag and expression form, syntax modes, depth limits.
3. **Renderer**: scopes, every standard tag rendered, partials, limits enforced, escaping.
4. **Standard filters**.
5. **Conformance**: Golden Liquid and liquid-spec runners and skip list.
6. **Extension API**: custom tags, blocks, filters, drops, partial sources.
7. **Analysis**.
8. **Hardening**: fuzzing, limit torture tests, an independent security review.
9. **Performance**: benchmarks against other engines, profiling pass.
10. **0.1**: documentation published, CI on Linux and macOS, the repository made public, the release prepared.

Each milestone shipped its documentation with its code, and every later change does the same: its `///` comments, the DocC article that covers it in `Sources/Liquid/Liquid.docc`, the README section, and a test in `Tests/DocumentationTests` for every sample. The articles:

| Article | Covers |
|---|---|
| *Getting started* | Parsing, rendering, reading an error, adding a filter |
| *Rendering*, *Partials*, *Escaping* | `render`, per-render limits and the deadline, scopes; `render` and `include`, `PartialSource`; `OutputEscaping`, `.safe` values |
| *Working with values* | `LiquidValue`, JSON, drops |
| *Bounding templates*, *Security* | Every limit and how to choose it; the threat model |
| *Errors and locations*, *Syntax modes* | `LiquidError`, locations; strict, warn and lax |
| *Filters* | Every standard filter, with its arguments and its errors |
| *Extending* | Custom filters, tags, blocks, drops and partial sources |
| *Analysis* | `TemplateAnalysis` and the syntax tree visitor |
| *Shopify compatibility* | The conformance suites and every deliberate difference |

The documentation of `main` is published to <https://franciscobretal.com/swift-liquid/documentation/liquid/> by the `pages` job of `ci.yml`.
