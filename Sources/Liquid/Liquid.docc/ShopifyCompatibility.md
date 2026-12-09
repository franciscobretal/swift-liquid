# Shopify compatibility

What "compatible with Shopify Liquid" means here, how it is measured, and the defaults that differ on purpose.

## Overview

The target is Shopify Liquid 5, the Ruby implementation. A template that Shopify parses should parse here, one that Shopify rejects should be rejected, and both should render the same output. A difference is a bug unless it is listed with its reason.

### What is measured

Compatibility is measured by the [Golden Liquid](https://github.com/jg-rp/golden-liquid) suite, a language-independent set of Liquid test cases checked against Shopify's implementation. The suite is vendored in the package's conformance tests at a pinned version, with its license.

The conformance runner is **parse-only** for now; rendering every case and comparing its output is the next step:

- A case Shopify renders must parse, in ``SyntaxMode/lax`` unless the case is marked strict, in which case in ``SyntaxMode/strict``.
- A case where Shopify raises an error must fail to parse.
- Cases for a stricter mode Shopify added after version 5.10 are not run, because this library does not have that mode.

More than a thousand cases run, and every one outside the skip list passes.

### The skip list

A case that does not pass is listed in `Tests/ConformanceTests/Resources/skip-list.json`, with a reason:

```json
{
  "name": "filters, append, missing argument",
  "reason": "Render time: filter arguments and input types are checked when the filter runs, not when the template is parsed."
}
```

Every entry today is a case whose error Shopify raises while *rendering*: a filter given the wrong number of arguments, a `for` loop whose `limit` is not a number, a range whose bounds are not integers, a comparison between a string and a number. A parse-only run cannot fail on those, so they wait for the rendering runner and the standard filters.

Read an entry's reason as the category of difference:

- **Render time**: the behaviour is the same as Shopify's; it just cannot be observed before rendering. These entries leave the list as the rendering runner and the standard filters land.
- **A deliberate difference**: a behaviour this library chooses not to copy, with the reason it does not. There are none yet.

A test fails when a listed case starts passing, so the list cannot outlive what it excuses.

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
