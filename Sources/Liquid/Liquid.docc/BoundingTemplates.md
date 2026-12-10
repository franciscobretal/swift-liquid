# Bounding templates

Keep any template, however it was written, within the time, memory and stack your application can spare.

## Overview

A template is a small program. When the people who write templates are not the people who run your application, a template may loop for a long time, nest deeply, or build a huge output, by accident or on purpose. ``LiquidLimits`` bounds each of those. Every limit is on by default, and a template that goes over one fails with a ``LiquidError`` instead of hanging, crashing or exhausting the process.

### The limits

| Limit | Default | What it bounds | Checked |
|---|---|---|---|
| ``LiquidLimits/maxSourceBytes`` | 1 MiB | UTF-8 bytes of template source | when parsing, before any other work |
| ``LiquidLimits/maxParseDepth`` | 100 | nesting of blocks, and separately of expressions | when parsing, before each nested level |
| ``LiquidLimits/maxPartialDepth`` | 32 | the chain of `render` and `include` | while rendering, before each partial is loaded |
| ``LiquidLimits/maxLoopIterations`` | 1,000,000 | loop iterations across one render | while rendering, before each iteration |
| ``LiquidLimits/maxRenderScore`` | 10,000,000 | the work of one render, in points | while rendering, before each piece of work |
| ``LiquidLimits/maxOutputBytes`` | 8 MiB | UTF-8 bytes of one render's output | while rendering, before each write |
| ``LiquidLimits/maxAssignBytes`` | 8 MiB | all values built by `assign` and `capture` in one render, added up; and each value a filter builds | while rendering, before each value is stored |
| ``LiquidLimits/maxRenderDuration`` | `nil` (no limit) | wall-clock time of one render | while rendering, as the render score grows |

Rendering checks each count limit before the work it bounds, and each standard filter checks ``LiquidLimits/maxAssignBytes`` before it allocates the value it builds (<doc:Filters> explains how a value's size is counted), so a breach stops the render before it allocates the memory or writes the bytes that would go over. A render can use other limits than its environment's: pass them in ``RenderOptions/limits``, and a deadline in ``RenderOptions/deadline``.

The render score charges work in proportion to its cost: one point for every tag, output and piece of text the render reaches, every loop iteration, every comparison, every `when` value, every filter call and every key read from a ``LiquidDrop``, one more point for every 32 bytes of text written, compared, searched or measured, and of every value a standard filter reads, and one for every element of an array or object walked. A filter that reads an array or object as text, such as `upcase` or `split` given an array, writes Ruby's inspection of it a character at a time, and scores a point for every value it visits and one for every 4 bytes it writes. A variable read searches the scopes from the innermost out, and scores a point for every scope it searches past the first two, so a read deep inside nested loops and partials costs what it takes. A name the template gives a variable, counter, loop variable, partial or argument is hashed whole each time it is read or stored, and scores a point for every 32 bytes each time, as does the text a `cycle` or a `for` loop keeps its position under; names shorter than that cost nothing. A partial's source costs a point per 4 bytes when it is parsed, which happens once per name in each render, and entering a partial costs 16 points each time it renders, for setting up its scope. These rates make a point of work on text take about as long as a point for a node, so the default limit bounds a render to about the same time, a fraction of a second in a release build, whatever mix of work its template does. The score bounds the work of a render whose loops are short but nested, whose partials are rendered many times, or whose values are large, which ``LiquidLimits/maxLoopIterations`` alone does not. Custom tags and blocks are counted by the same rules, through their ``RenderContext``; <doc:Extending> lists how.

The deadline, from ``LiquidLimits/maxRenderDuration`` or ``RenderOptions/deadline``, is checked whenever the render score crosses a multiple of 1,024, when a loop starts, and after each call to the ``PartialSource``. It is checked between pieces of work, not during one, so a render stops soon after its time runs out rather than at the instant; how soon depends on the largest single piece of work, which the other limits bound.

There is no default deadline because the render score already bounds the work a render does: with the default limits, every template the repository's torture tests and fuzzers build to multiply work stops within about 0.3 to 0.8 s in a release build. A deadline bounds what the score cannot see: time spent in your ``PartialSource``, your drops and your filters, and time the process spends on other work. Set one when those may be slow, or when a response must arrive by a fixed time.

``LiquidLimits/maxAssignBytes`` adds up every value `assign` and `capture` store in one render, and gives nothing back when a variable is overwritten: a loop that captures a large string on every iteration fails once the total passes the limit, though each value alone fits. A value a filter returns is checked on its own against the same limit, before it is used.

### Set limits

``LiquidLimits`` is a struct of plain properties. Start from ``LiquidLimits/default`` and change what you need, or pass only the limits you change to the initializer:

```swift
var limits = LiquidLimits.default
limits.maxSourceBytes = 64 * 1024
limits.maxParseDepth = 40

let environment = Environment(limits: limits)
let sameLimits = LiquidLimits(maxSourceBytes: 64 * 1024, maxParseDepth: 40)
// limits == sameLimits
```

### The stack bound on nesting

Parsing an expression takes stack in proportion to how deeply it nests, and so does freeing a parsed template. ``LiquidLimits/maxParseDepth`` therefore cannot be raised without bound: values above ``LiquidLimits/maxSafeParseDepth`` (128) act as 128. At that depth parsing and freeing fit in a 512 KiB stack, the size of a secondary thread on Darwin, in debug builds, with blocks and expressions both at the limit at once.

Blocks and expressions count separately: at the default, a template may nest 100 `if` blocks and still use, inside the innermost one, an expression nested nearly 100 levels deep, such as `a[b[c[…]]]`.

Rendering nests the same way, and partials add to it: a partial rendered inside a block of a partial rendered inside another block goes deeper with each level. A render therefore fails with ``LimitKind/partialDepth`` when partials and the blocks inside them nest more than 160 levels in all, each partial counting as three and each body a custom block renders as two, whatever ``LiquidLimits/maxPartialDepth`` allows: about 79 custom blocks nested in each other. Rendering at that bound fits in a 512 KiB stack in release builds, using about 240 KiB in the worst case measured. Debug builds keep every temporary on the stack and need 1 MiB, using about 670 KiB: render in a debug build on a thread with at least that much stack, such as the main thread or a `Thread` whose `stackSize` you set. Both figures assume your custom tags keep small frames of their own on the stack while they render bodies; a node that holds large values on the stack, or calls deeply into code of yours around ``RenderContext/render(_:with:)``, needs more.

### When a limit is breached

Going over a limit, while parsing or while rendering, throws a ``LiquidError`` whose ``LiquidError/kind`` is ``LiquidError/Kind/limitExceeded(_:)``, with a ``LimitKind`` naming the limit. Match on it to tell a template that is too big or too deep from one that is malformed:

```swift
let menu =
    String(repeating: "{% for item in menu.items %}<li>{{ item.title }}", count: 50)
    + String(repeating: "</li>{% endfor %}", count: 50)

do {
    _ = try environment.parse(menu, name: "menu")
} catch let error as LiquidError where error.kind == .limitExceeded(.parseDepth) {
    print(error)
    // Liquid limit (parseDepth) error (menu:1:1921): Nesting too deep: the limit is 40 levels
}
```

Limit errors are never recovered from: ``SyntaxMode/lax`` and ``SyntaxMode/warn`` recover from malformed markup, but a breached limit fails the parse in every mode.

### Choose limits for templates you did not write

The defaults are generous enough for any template a person writes by hand, and small enough that one breach cannot take down a server. To choose your own:

- **Source size.** Set ``LiquidLimits/maxSourceBytes`` to the largest template you would accept in your editor or upload form; check it there too, so a person sees the limit before saving.
- **Nesting.** Few hand-written templates nest more than ten blocks. Lowering ``LiquidLimits/maxParseDepth`` costs nothing and shrinks the worst case further.
- **Rendering.** ``LiquidLimits/maxOutputBytes`` and ``LiquidLimits/maxAssignBytes`` bound the memory a render builds, apart from the values your application passes in; multiply them by the number of renders you run at once to see the worst case for the process. ``LiquidLimits/maxRenderDuration`` bounds latency.
- **Several kinds of template.** An ``Environment`` is cheap to build. Keep one per kind of template if their limits differ, such as one for page templates and a stricter one for short snippets.

<doc:Security> states the threat model these limits serve, and how the repository tests them.
