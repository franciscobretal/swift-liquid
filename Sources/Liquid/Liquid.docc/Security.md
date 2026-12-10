# Security

What the library defends against when it renders templates and data it did not write, what it leaves to you, and how that is tested.

## Overview

The library is built to run inside a long-running process, such as a server, on templates written by people who do not run that process. This article states the threat model those templates are held to. <doc:BoundingTemplates> explains the limits that enforce most of it, and <doc:Escaping> explains output escaping.

### What a template cannot do

Whatever its source and data, a template rendered by the library:

- **Cannot crash the process.** Parsing, rendering, analysis, JSON reading and every standard filter throw a ``LiquidError`` (or ``LiquidJSONError``) on any input instead of trapping. The library contains no force unwraps, forced casts or unchecked arithmetic on input; recursion is bounded by ``LiquidLimits/maxParseDepth``, the rendering nesting bound and ``LiquidValue/maxSafeDecodingDepth``, and fits the stack sizes <doc:BoundingTemplates> gives.
- **Cannot run unbounded.** Every loop counts against ``LiquidLimits/maxLoopIterations``, and every piece of work against ``LiquidLimits/maxRenderScore``, at rates that keep a render stopped by the default limits to a fraction of a second in a release build. That includes work that does not look like a loop: searching nested scopes, entering a partial, comparing, sorting or flattening large values, and reading drops.
- **Cannot allocate without bound.** Output, assignments and every value a filter builds are checked against ``LiquidLimits/maxOutputBytes`` and ``LiquidLimits/maxAssignBytes`` *before* the memory is allocated, so a template that doubles a string in a loop fails instead of growing.
- **Cannot reach outside its data.** A template reads only the values passed to ``Template/render(_:options:)``, the registers in ``RenderOptions``, and the partials your ``PartialSource`` returns. There is no file, network, environment or reflection access, and nothing persists from one render to the next: each render starts with fresh variables, counters, `cycle` positions and limit counts, so one render cannot observe or influence another.
- **Cannot bypass escaping.** Under ``OutputEscaping/html``, every value written is escaped unless it is ``LiquidValue/safe(_:)``, and the standard filters never turn plain text into safe text without escaping it.

### What remains your responsibility

- **Your extensions.** Custom tags, blocks, filters and drops run your code. The library counts what they do through ``RenderContext`` and ``FilterContext``, but cannot bound code that does not go through them; keep that code bounded and free of traps.
- **Your data.** Values you pass in are trusted: the limits bound what a template does with them, not what they cost you to build. A drop that computes an expensive value on every read costs that on every read.
- **Wall-clock time.** The render score bounds CPU work, so there is no default ``LiquidLimits/maxRenderDuration``. Set one when your ``PartialSource`` or drops do I/O, or when a render must finish by a deadline.
- **Concurrency.** ``Environment`` and ``Template`` are `Sendable` and may be shared between threads. Run as many renders at once as your memory allows: multiply the output and assignment limits by that number to bound the worst case.
- **Where output goes.** ``OutputEscaping/html`` makes output safe in HTML text and quoted attributes. It does not make output safe inside a `<script>` element, an unquoted attribute, a URL or CSS; templates that write there need a filter that escapes for that context.

### How it is tested

Besides unit, end-to-end and conformance tests, the repository tests these promises directly:

- **Limit torture tests** set each limit to its default and check that a template at the limit renders and one past it fails with the right ``LimitKind`` and location; and they combine features to multiply work (nested loops, partials that render themselves many times, `capture` and `append` doubling, filters that grow strings, deep JSON, drops that contain themselves, `cycle` and `tablerow` with tens of thousands of arguments, every standard filter on a million elements), each of which must fail with the documented error within a fixed time.
- **Coverage-guided fuzzing** with libFuzzer drives the parser in each syntax mode, parse and render together with hostile data, partials and tight limits, the JSON reader, analysis that follows partials, and every standard filter. Beyond not crashing, the harnesses check that a limit error appears only when the limit is exceeded and never silently, that output and assignments stay within their limits, that parsing is deterministic, that the syntax modes agree where they should, and that escaped output never contains unescaped text. Every finding is fixed with a regression test, and its input is kept to replay in every run.
- **Sanitizers.** The test suite runs under the address, thread and undefined-behaviour sanitizers in continuous integration.

To report a vulnerability, follow the repository's security policy.
