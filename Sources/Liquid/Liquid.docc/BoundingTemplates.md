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
| ``LiquidLimits/maxRenderDuration`` | 5 seconds | wall-clock time of one render or analysis | as the render score grows, every 64 loop iterations, after each call to the partial source, and while a filter reads elements |

Rendering checks each count limit before the work it bounds, and each standard filter checks ``LiquidLimits/maxAssignBytes`` before it allocates the value it builds (<doc:Filters> explains how a value's size is counted), so a breach stops the render before it allocates the memory or writes the bytes that would go over. A render can use other limits than its environment's: pass them in ``RenderOptions/limits``, and a deadline in ``RenderOptions/deadline``.

The render score charges work in proportion to its cost: one point for every tag, output and piece of text the render reaches, every loop iteration, every comparison, every `when` value, every filter call and every key read from a ``LiquidDrop``, one more point for every 32 bytes of text written, compared, searched or measured, and of every value a standard filter reads, one for every element of an array or object walked or visited by an array filter, and one for every step of a variable's path, such as `.title` in `product.title`. A filter that reads an array or object as text, such as `upcase` or `split` given an array, writes Ruby's inspection of it a character at a time, and scores a point for every value it visits and one for every 4 bytes it writes. A variable read searches the scopes from the innermost out, and scores a point for every scope it searches past the first two, so a read deep inside nested loops and partials costs what it takes. A key read through `self` is such a read, plus the point of a drop key read, in a standard filter as in a path; through a `self` passed into a partial, a point more for each partial scope it passes to find the one it reads, at most one per partial. A name the template gives a variable, counter, loop variable, partial, argument or alias is hashed whole each time it is read or stored, and scores a point for every 32 bytes each time, as does a key looked up in an object or a drop, in a path, with `contains` or by a filter such as `map`, and the text a `cycle` or a `for` loop keeps its position under; names and keys shorter than that cost nothing. Each keyword argument of `render` and `include` scores a point, and `render` scores binding its arguments again each time it renders. Reading a loop object whole, as `{% assign loop = forloop %}` does, scores a point for each of its fields and of every `parentloop` it holds. A partial's source costs a point per byte when it is parsed, which happens once per name in each render, and entering a partial costs 16 points each time it renders, for setting up its scope. A string read as a number, by a math filter, an integer argument, a range or `tablerow`, is read no further than its first 128 bytes, and a string a math filter or `sum` reads as a float of more than 19 digits scores a point for every 4 bytes of it, 32 for the longest, because reading one divides numbers of hundreds of bits. Some filters do more work per byte than reading, and score it: each `date` directive scores 6 points, and its padding a point per 8 bytes; each float a math filter computes with scores 10, and writing a float as text 6; `upcase`, `downcase` and `capitalize` score a further point per 32 bytes of ASCII text or per 4 bytes of other text, and `capitalize` one more per 8 bytes; `base64_decode` and `base64_url_safe_decode` score a point per 8 bytes, and `strip_html` a point per 8 bytes and 4 more for any text. These rates make a point of work on text take about as long as a point for a node, so the default limit bounds a render to about the same time, about 1.5 s in a release build, whatever mix of work its template does. A realistic page scores far less: a collection page of 2,000 products, each rendered through two partials, scores about 250,000 points and renders in under 0.1 s, and a page like it that reaches the default score renders in about 0.4 s on an Apple M4, well inside that bound, though it would write far more than 8 MiB and stop at ``LiquidLimits/maxOutputBytes`` first. The score bounds the work of a render whose loops are short but nested, whose partials are rendered many times, or whose values are large, which ``LiquidLimits/maxLoopIterations`` alone does not. Custom tags and blocks are counted by the same rules, through their ``RenderContext``; <doc:Extending> lists how.

The deadline, from ``LiquidLimits/maxRenderDuration`` or ``RenderOptions/deadline``, is checked whenever the render score crosses a multiple of 1,024, every 64 loop iterations, after each call to the ``PartialSource``, and while a standard filter steps through the elements it reads. It is checked between pieces of work, not during one, so a render stops soon after its time runs out rather than at the instant: a 100 ms deadline holds within about 20 ms in a release build. One pass over a long string the host passed in, such as `contains`, `slice` or `upcase` on it, is scored before it starts but not interrupted, and can run past the deadline by the time it takes: up to about 0.35 s for every 100 MB of text in a release build. A host that passes strings that long should expect a deadline to hold within that.

The score bounds the work a render does in proportion to what it does; the default deadline of 5 seconds is the backstop. It bounds what the score cannot see, such as time spent in your ``PartialSource``, your drops and your filters, a machine busy with other work, and any work the score undercounts. At 5 seconds it leaves room for a render that spends the whole default score on a slow machine, and still stops a runaway render within seconds. Set a shorter one when a response must arrive sooner.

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

Rendering nests the same way, and partials add to it: a partial rendered inside a block of a partial rendered inside another block goes deeper with each level. A render therefore fails with ``LimitKind/partialDepth`` when partials and the blocks inside them nest more than 160 levels in all, each partial counting as three, whether `render` or a custom tag renders it, and each body a custom block renders as two, whatever ``LiquidLimits/maxPartialDepth`` allows: about 79 custom blocks nested in each other. Rendering at that bound fits in a 512 KiB stack in release builds, using about 256 KiB in the worst case measured, with `tablerow` the deepest block. Debug builds keep every temporary on the stack and need 1 MiB, using about 700 KiB: render in a debug build on a thread with at least that much stack, such as the main thread or a `Thread` whose `stackSize` you set. Both figures assume your custom tags keep small frames of their own on the stack while they render bodies; a node that holds large values on the stack, or calls deeply into code of yours around ``RenderContext/render(_:with:)``, needs more.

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
- **Rendering.** ``LiquidLimits/maxOutputBytes`` and ``LiquidLimits/maxAssignBytes`` bound the memory a render builds, apart from the values your application passes in; multiply them by the number of renders you run at once to see the worst case for the process. Partials parsed from source add to that: a parsed template holds 20 to 30 times its source, and the default score lets a render parse about 10 MiB of partials, about 300 MiB in the worst case. Lower ``LiquidLimits/maxRenderScore``, or return parsed templates from your ``PartialSource``, which are not charged, if that is too much. ``LiquidLimits/maxRenderDuration`` bounds latency.
- **JSON.** A value read from JSON takes about 5 times the size of its text in memory for typical data, and up to 25 times in the worst case, an array of one-digit numbers (40 while its arrays grow): cap the size of the documents you accept. <doc:WorkingWithValues> has the details.
- **Several kinds of template.** An ``Environment`` is cheap to build. Keep one per kind of template if their limits differ, such as one for page templates and a stricter one for short snippets.

<doc:Security> states the threat model these limits serve, and how the repository tests them.
