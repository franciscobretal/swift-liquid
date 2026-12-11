# Security

What the library defends against when it renders templates and data it did not write, what it leaves to you, and how that is tested.

## Overview

The library is built to run inside a long-running process, such as a server, on templates written by people who do not run that process. This article states the threat model those templates are held to. <doc:BoundingTemplates> explains the limits that enforce most of it, and <doc:Escaping> explains output escaping.

### What a template cannot do

Whatever its source and data, a template rendered by the library:

- **Cannot crash the process.** Parsing, rendering, JSON reading and every standard filter throw a ``LiquidError`` (or ``LiquidJSONError``) on any input instead of trapping, and analysis, which never throws, lists what it could not follow as ``AnalysisProblem``s. The library contains no force unwraps, forced casts or unchecked arithmetic on input; recursion is bounded by ``LiquidLimits/maxParseDepth``, the rendering nesting bound and ``LiquidValue/maxSafeDecodingDepth``, and fits the stack sizes <doc:BoundingTemplates> gives.
- **Cannot run unbounded.** Every loop counts against ``LiquidLimits/maxLoopIterations``, and every piece of work against ``LiquidLimits/maxRenderScore``, in proportion to what it costs, so a render that spends the whole default score takes about 1.5 s in a release build. That includes work that does not look like a loop: searching nested scopes, hashing a long name or key, following a long path, binding a partial's arguments, entering a partial, comparing, sorting or flattening large values, and reading drops. ``LiquidLimits/maxRenderDuration``, 5 seconds by default, is the backstop for what the score does not see or undercounts.
- **Cannot allocate without bound.** Output, assignments and every value a filter builds are checked against ``LiquidLimits/maxOutputBytes`` and ``LiquidLimits/maxAssignBytes`` *before* the memory is allocated, so a template that doubles a string in a loop fails instead of growing.
- **Cannot reach outside its data.** A template reads only the values passed to ``Template/render(_:options:)``, the registers in ``RenderOptions``, and the partials your ``PartialSource`` returns. There is no file, network, environment or reflection access, and nothing persists from one render to the next: each render starts with fresh variables, counters, `cycle` positions and limit counts, so one render cannot observe or influence another.
- **Cannot bypass escaping.** Under ``OutputEscaping/html``, every value written is escaped unless it is ``LiquidValue/safe(_:)``, and the standard filters never turn plain text into safe text without escaping it.

### What remains your responsibility

- **Your extensions.** Custom tags, blocks, filters and drops run your code. The library counts what they do through ``RenderContext`` and ``FilterContext``, but cannot bound code that does not go through them; keep that code bounded and free of traps.
- **Your data.** Values you pass in are trusted: the limits bound what a template does with them, not what they cost you to build. A drop that computes an expensive value on every read costs that on every read.
- **Wall-clock time.** The render score bounds the work the library does, and the default ``LiquidLimits/maxRenderDuration`` of 5 seconds bounds everything else, such as I/O in your ``PartialSource`` or drops. Set a shorter one when a render must finish sooner.
- **Concurrency.** ``Environment`` and ``Template`` are `Sendable` and may be shared between threads. Run as many renders at once as your memory allows: multiply the output and assignment limits by that number to bound the worst case.
- **Where output goes.** ``OutputEscaping/html`` makes output safe in HTML text and quoted attributes. It does not make output safe inside a `<script>` element, an unquoted attribute, a URL or CSS; templates that write there need a filter that escapes for that context.

### How it is tested

Besides unit, end-to-end and conformance tests, the repository tests these promises directly:

- **Limit torture tests** set each limit to its default and check that a template at the limit renders and one past it fails with the right ``LimitKind`` and location; and they combine features to multiply work (nested loops, partials that render themselves many times, `capture` and `append` doubling, filters that grow strings, deep JSON, drops that contain themselves, `cycle` and `tablerow` with tens of thousands of arguments, every standard filter on a million elements), each of which must fail with the documented error within a fixed time.
- **Coverage-guided fuzzing** with libFuzzer drives the parser in each syntax mode, parse and render together with hostile data, partials and custom tags and blocks, the JSON reader, analysis that follows partials, and every standard filter, called directly and from a template. One input in eight runs with the default limits but a tenth of the render score, the rest with tight ones. Beyond not crashing, the harnesses check:
  - that every error is a ``LiquidError`` with a message, and a well-formed location when it has one;
  - that a render takes no more CPU time than its render score allows, at a generous rate per point;
  - that output and every string a render builds stay within ``LiquidLimits/maxOutputBytes`` and ``LiquidLimits/maxAssignBytes``, and that a render stopped by the output limit writes more than it once the limit is raised;
  - that raising the render limits never makes a render that finishes fail or change its output;
  - that parsing and rendering give the same result twice in one process, and that the syntax modes agree where they should;
  - that, with HTML escaping on and no markup characters in the template, no `<`, `>`, `"` or `'` from the data reaches the output, and every `&` starts an entity.

  The fuzzers do not check that a limit error is raised only when its limit is exceeded, beyond the output limit, nor that every error carries a location. Swift seeds its hashing once per process, so they cannot check that output does not depend on the seed; the library keeps objects in insertion order, and writes nothing in the order of a hashed collection. Every finding is fixed with a regression test, and its input is kept to replay in every run.
- **Sanitizers.** The test suite runs under the address and undefined-behaviour sanitizers in continuous integration, and under the thread sanitizer except for the suites that time renders, which do nothing concurrent.

To report a vulnerability, follow the repository's security policy.
