# Shopify compatibility

What "compatible with Shopify Liquid" means here, how it is measured, and the defaults that differ on purpose.

## Overview

The target is Shopify Liquid 5, the Ruby implementation. A template that Shopify parses should parse here, one that Shopify rejects should be rejected, and both should render the same output. A difference is a bug unless it is listed with its reason.

### What is measured

Compatibility is measured by the [Golden Liquid](https://github.com/jg-rp/golden-liquid) suite, a language-independent set of Liquid test cases checked against Shopify's implementation. The suite is vendored in the package's conformance tests at a pinned version, with its license.

The conformance runner renders every case through the public API, with Shopify's behaviour: ``SyntaxMode/lax`` unless the case is marked strict, in which case ``SyntaxMode/strict``; ``OutputEscaping/none``; the case's data as globals, and its partials served by a ``PartialSource``.

- A case Shopify renders must parse, and render exactly Shopify's output.
- A case where Shopify raises an error must fail, either when it is parsed or when it is rendered.
- Cases for a stricter mode Shopify added after version 5.10 are not run, because this library does not have that mode.

Of the suite's 1,134 cases, 1,132 run and **all 1,132 pass**: 1,005 render Shopify's output, and 127 fail where Shopify fails, 30 when parsed and 97 when rendered. The other 2 are for the stricter mode. None is skipped.

Shopify's own [liquid-spec](https://github.com/Shopify/liquid-spec) suite is not run yet. Its cases are written in YAML, which the conformance tests cannot read without a dependency, and many of them render Ruby test objects that would first need Swift equivalents.

### The skip list

A case that does not pass is listed in `Tests/ConformanceTests/Resources/skip-list.json`, with the stage at which it fails here and the reason. An entry has this shape (the case named is an illustration; the suite has none like it):

```json
{
  "name": "filters, plus, integer overflow",
  "fails": "render",
  "reason": "Deliberate difference: integer arithmetic that overflows Int is a render error; Ruby integers grow without bound."
}
```

`fails` is `"parse"` or `"render"` for a case that throws at that stage, and is left out for one that renders, but not what Shopify renders. A case is listed only for a *deliberate difference*: a behaviour this library chooses not to copy, from the table under *Deliberate differences* below or from the filters' own differences in <doc:Filters>, and the reason names it. Anything else that fails is a bug to fix, not to list.

The list is empty today: no Golden Liquid case exercises a deliberate difference. A test fails when a listed case starts passing, or fails at another stage than its entry says, so the list cannot outlive what it excuses.

### Defaults that differ from Shopify

Two defaults differ, both because they fail safe for templates your application did not write:

| Setting | This library | Shopify | Why |
|---|---|---|---|
| ``Environment/syntax`` | ``SyntaxMode/strict`` | lax | a mistake is reported when the template is saved, with its location, instead of being silently reinterpreted |
| ``Environment/outputEscaping`` | ``OutputEscaping/html`` | never escapes | text from people other than the template's author cannot inject markup |

Shopify's behaviour is one line away:

```swift
let shopify = Environment(syntax: .lax, outputEscaping: .none)
```

When the conformance suite renders, it renders with ``OutputEscaping/none``, which is exact Shopify behaviour.

### Undefined variables

``UndefinedMode/lenient``, the default, matches Shopify: a missing variable is `nil` and renders nothing. ``UndefinedMode/strict`` makes reading one an error.

### Deliberate differences

Each difference below makes a template fail safe where Shopify's behaviour would depend on the host's trust in it, or could not be bounded:

| Behaviour | This library | Shopify | Why |
|---|---|---|---|
| Output escaping | ``OutputEscaping/html`` by default | never escapes | see *Defaults that differ from Shopify* |
| `capture` under ``OutputEscaping/html`` | stores the captured text as a `.safe` value | stores a plain string | the text was escaped as it was captured; escaping it again when it is output would escape it twice |
| A partial name under ``OutputEscaping/html`` | `include` accepts a `.safe` value, such as a captured name, as a name | every value is a plain string | follows from the line above |
| Globals inside `render` | visible, alongside the arguments | not visible: a rendered partial sees only its arguments and the static environment | an application passes its objects as globals and expects every partial to see them |
| `increment` and `decrement` inside `render` | a counter named like a global starts from the global's value | starts from 0 | follows from the line above: the same template behaves the same inside a partial and outside it |
| Integer arithmetic that overflows `Int` | a ``LiquidError/Kind/render`` error | Ruby integers grow without bound | a fixed-width integer cannot hold the result, and a silently wrapped one would be wrong |
| Nesting across partials | fails with ``LimitKind/partialDepth`` past 160 levels of blocks and partials, whatever ``LiquidLimits/maxPartialDepth`` allows | limited only by the Ruby stack | the render's native stack is bounded; see <doc:BoundingTemplates> |
| Values nested more than 64 levels | writing, inspecting, comparing with `==` or `!=`, matching with `when` or searching with `contains` fails with ``LiquidError/Kind/render``, located at the tag or output | Ruby recurses, and raises on a cycle | values from a drop may contain themselves; a walk over them must end |
| Assigned memory | ``LiquidLimits/maxAssignBytes`` counts every `assign` and `capture` in a render, added up | no limit by default | a loop that captures a large string on every iteration must not exhaust memory |
| Default limits | every limit in <doc:BoundingTemplates> is on | resource limits are off unless the host sets them | templates the host did not write must not hang or exhaust the process |
| Inspecting a string with unassigned code points | escaped as `\u` when the Swift runtime's Unicode version leaves them unassigned | escaped when Ruby's Unicode version (15.0 for Ruby 3.3) leaves them unassigned | the standard library's Unicode tables decide; a code point assigned in a newer Unicode version prints as it is |
| A `cycle` group named by a value | groups are told apart by the value's type and text | groups are told apart by the value itself | equal-looking arrays, objects and drops share a group here; this needs no hashing of arbitrarily large values |
