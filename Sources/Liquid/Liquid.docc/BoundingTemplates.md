# Bounding templates

Keep any template, however it was written, within the time, memory and stack your application can spare.

## Overview

A template is a small program. When the people who write templates are not the people who run your application, a template may loop for a long time, nest deeply, or build a huge output, by accident or on purpose. ``LiquidLimits`` bounds each of those. Every limit is on by default, and a template that goes over one fails with a ``LiquidError`` instead of hanging, crashing or exhausting the process.

### The limits

| Limit | Default | What it bounds | Checked |
|---|---|---|---|
| ``LiquidLimits/maxSourceBytes`` | 1 MiB | UTF-8 bytes of template source | when parsing, before any other work |
| ``LiquidLimits/maxParseDepth`` | 100 | nesting of blocks, and separately of expressions | when parsing, before each nested level |
| ``LiquidLimits/maxPartialDepth`` | 32 | the chain of `render` and `include` | while rendering, before each partial |
| ``LiquidLimits/maxLoopIterations`` | 1,000,000 | loop iterations across one render | while rendering, before each partial |
| ``LiquidLimits/maxRenderScore`` | 10,000,000 | nodes evaluated plus loop iterations in one render | while rendering, before each partial |
| ``LiquidLimits/maxOutputBytes`` | 8 MiB | UTF-8 bytes of one render's output | while rendering, before each partial |
| ``LiquidLimits/maxAssignBytes`` | 8 MiB | one value built by `assign`, `capture` or a filter | while rendering, before each partial |
| ``LiquidLimits/maxRenderDuration`` | `nil` (no limit) | wall-clock time of one render | while rendering, before each partial |

Rendering checks each limit before the work it bounds, so a breach stops the render before it allocates the memory or writes the bytes that would go over. A render can use other limits than its environment's: pass them in ``RenderOptions/limits``, and a deadline in ``RenderOptions/deadline``.

The render score counts one point for every tag, output and piece of text the render reaches, and one for every loop iteration. It bounds the work of a render whose loops are short but nested, or whose partials are rendered many times, which ``LiquidLimits/maxLoopIterations`` alone does not.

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

Rendering nests the same way, and partials add to it: a partial rendered inside a block of a partial rendered inside another block goes deeper with each level. A render therefore fails with ``LimitKind/partialDepth`` when partials and the blocks inside them nest more than 160 levels in all, each partial counting as three, whatever ``LiquidLimits/maxPartialDepth`` allows. Rendering at that bound fits in a 512 KiB stack in release builds; debug builds, which keep every temporary on the stack, need about twice that.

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
- **Rendering.** ``LiquidLimits/maxOutputBytes`` and ``LiquidLimits/maxAssignBytes`` bound memory per render; multiply them by the number of renders you run at once to see the worst case for the process. ``LiquidLimits/maxRenderDuration`` bounds latency.
- **Several kinds of template.** An ``Environment`` is cheap to build. Keep one per kind of template if their limits differ, such as one for page templates and a stricter one for short snippets.
