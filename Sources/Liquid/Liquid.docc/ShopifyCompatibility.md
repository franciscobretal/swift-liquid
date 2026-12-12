# Shopify compatibility

What "compatible with Shopify Liquid" means here, how it is measured, and the defaults that differ on purpose.

## Overview

The target is Shopify Liquid 5, the Ruby implementation. A template that Shopify parses should parse here, one that Shopify rejects should be rejected, and both should render the same output. A difference is a bug unless it is listed with its reason.

### What is measured

Compatibility is measured by two suites checked against Shopify's implementation, both vendored in the package's conformance tests at a pinned version, with their licenses:

- [Golden Liquid](https://github.com/jg-rp/golden-liquid), a language-independent set of Liquid test cases.
- Shopify's own [liquid-spec](https://github.com/Shopify/liquid-spec), at commit `84bf25e0edbca5f7e530574788b0f875ab331f50`, whose expectations are those of Shopify Liquid 5.13.0, the version its Gemfile pins. Its YAML is converted to one JSON file by `scripts/convert-liquid-spec`, a developer tool that uses only Ruby's standard library; neither the build nor the tests run it, and the package gains no dependency.

The conformance runner renders every case through the public API, with Shopify's behaviour: ``OutputEscaping/none``, the case's data as globals, and its partials served by a ``PartialSource``.

- A case Shopify renders must parse, and render exactly Shopify's output.
- A case where Shopify raises an error must fail with a ``LiquidError``: at the stage Shopify raises it, parsing or rendering, where the suite says, as liquid-spec does with `parse_error` and `render_error`, and at either stage where it does not, as in Golden Liquid. A breached limit does not count: the error must be one Shopify would raise. The nesting limits are the exception where Shopify raises `Nesting too deep`, its own limit on blocks or partials nested past 100 levels.
- The wording of an error is not compared: it is Ruby's.

#### Golden Liquid

A case runs in ``SyntaxMode/lax`` unless it is marked strict, in which case ``SyntaxMode/strict``. Cases for a stricter mode Shopify added after version 5.10 are not run, because this library does not have that mode.

Of the suite's 1,134 cases, 1,132 run and **all 1,132 pass**: 1,005 render Shopify's output, and 127 fail where Shopify fails, 25 when parsed and 102 when rendered. The other 2 are for the stricter mode. None is skipped.

#### liquid-spec

A case runs in the modes liquid-spec picks for an engine that parses strict and lax: ``SyntaxMode/strict`` when it declares no mode or declares strict, and ``SyntaxMode/lax`` when it declares lax, once in each mode it declares. Dates are rendered at liquid-spec's fixed moment, 2024-01-01 00:01:58 UTC. liquid-spec's portable test objects, such as `BooleanDrop`, `MethodDrop` and `SequenceDrop`, have Swift versions in the conformance tests.

The conversion keeps the four suites that can run outside Shopify's own platform, `basics`, `liquid_ruby`, `liquid_ruby_lax` and `partials`, 3,194 cases, and leaves out four, 4,201 cases:

| Suite left out | Cases | Why |
|---|---|---|
| `parser_errors` | 1,905 | every case needs strict2, a parse mode added after 5.10 that this library does not have |
| `shopify_production_recordings` | 2,260 | every case renders errors inline, and many need platform-specific objects and filters |
| `shopify_theme_dawn` | 26 | platform-specific |
| `benchmarks` | 10 | performance benchmarks, which liquid-spec does not run by default |

Of the 3,194 cases kept, 451 cannot run here and are left out by category. A category is decided by what the case needs: liquid-spec also tags cases about Ruby's types and objects, but a case so tagged runs when its data is plain JSON and every test object it names is a standard one. A case in several categories counts in the first:

| Category | Cases | Why |
|---|---|---|
| Renders errors inline | 103 | the case renders an error into the output (`render_errors`); here errors are thrown |
| Needs strict2 | 12 | the case declares only strict2, or strict2's handling of blank bodies |
| Platform-specific | 13 | the case needs Shopify's platform: its filters, its `blank`, its resource limits, its error format or ActiveSupport |
| Ruby test objects | 221 | the case names a Ruby test object of liquid-spec's own tests, such as one with a custom `to_s`, that is not one of its standard, portable objects |
| Invalid UTF-8 | 5 | the case needs strings that are not valid UTF-8, which a Swift `String` cannot hold |
| Data JSON cannot hold | 97 | the case's data has a key that is not a string (81), a Ruby date (7), an integer wider than 64 bits (7), a Ruby symbol (1) or a value that contains itself (1) |

The other 2,743 cases make 2,754 runs, 11 of them running in both modes. **2,740 runs pass** and 14 are in the skip list.

### The skip list

A case that does not pass is listed in `Tests/ConformanceTests/Resources/skip-list.json`, an array of entries. Each entry has a `suite`, `"golden-liquid"` or `"liquid-spec"`; a `name`, the case's name in the suite, with liquid-spec's `[error_mode=…]` suffix when the case runs in several modes; a `reason`; and, for a case that throws here, `fails`, the stage at which it throws, `"parse"` or `"render"`. `fails` is left out for a case that renders, but not what Shopify renders.

A reason starts with what kind of difference it is:

- `deliberate:` a behaviour this library chooses not to copy, from the table under *Deliberate differences* below or from the filters' own differences in <doc:Filters>.
- `bug:` a difference to fix.
- `API:` the case needs something the public API does not offer, such as a drop that throws.
- `harness:` the case depends on how liquid-spec hands data to Shopify, which has no counterpart here.
- `unconfirmed:` the case's expectation could not be matched with Shopify Liquid 5's source, and waits for a check against it.

Golden Liquid has no entry: none of its cases exercises a difference. liquid-spec has 14: 9 `deliberate:` for an unknown filter in strict mode; 3 `harness:` for counters named like a global; 1 `API:` for liquid-spec's `ErrorDrop`; and 1 `unconfirmed:`. A test fails when a listed case starts passing, or fails at another stage than its entry says, so the list cannot outlive what it excuses.

Shopify Liquid 5.13 added `self`, the object that reads the variables in scope by name, to the language in every parse mode, so the target includes it, and all 31 of liquid-spec's runs that use it pass. strict2 is different: it is a third parse mode, which Shopify added beside strict and lax in 5.11; this library offers ``SyntaxMode/strict``, ``SyntaxMode/warn`` and ``SyntaxMode/lax`` and does not add it.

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
| A string read as a number | read no further than its first 128 bytes, so a longer run of padding or leading zeros reads as 0, a string longer than that is never a decimal and the math filters read it as its leading integer, and an integer argument is valid when its first 128 bytes are, whatever follows | reads the whole string | a coercion of a long string must not cost time the render score does not see |
| Integer arithmetic that overflows `Int` | a ``LiquidError/Kind/render`` error | Ruby integers grow without bound | a fixed-width integer cannot hold the result, and a silently wrapped one would be wrong |
| Nesting across partials | fails with ``LimitKind/partialDepth`` past 160 levels of blocks and partials, whatever ``LiquidLimits/maxPartialDepth`` allows; a partial counts three levels, whether `render` or a custom tag renders it, and a custom block's body two, so about 79 custom blocks nest | limited only by the Ruby stack | the render's native stack is bounded; see <doc:BoundingTemplates> |
| Values nested more than 64 levels | writing, inspecting, comparing with `==` or `!=`, matching with `when` or searching with `contains` fails with ``LiquidError/Kind/render``, located at the tag or output | Ruby recurses, and raises on a cycle | values from a drop may contain themselves; a walk over them must end |
| Assigned memory | ``LiquidLimits/maxAssignBytes`` counts every `assign` and `capture` in a render, added up | no limit by default | a loop that captures a large string on every iteration must not exhaust memory |
| Default limits | every limit in <doc:BoundingTemplates> is on, a 5-second deadline included | resource limits are off unless the host sets them | templates the host did not write must not hang or exhaust the process |
| Inspecting a string with unassigned code points | escaped as `\u` when the Swift runtime's Unicode version leaves them unassigned | escaped when Ruby's Unicode version (15.0 for Ruby 3.3) leaves them unassigned | the standard library's Unicode tables decide; a code point assigned in a newer Unicode version prints as it is |
| Markup in ``SyntaxMode/lax`` that the strict grammar accepts | read with the strict grammar; Shopify's lax expressions read only what it rejects, except in `assign`, `capture`, `case`, `when`, `cycle`, `tablerow`, `include` and `render`, which every mode reads with them | read with the lax expressions, which reject some of it: `{% if a ==b %}` raises `Unknown operator ==b` | one grammar reads every well-formed template the same way in every mode, so switching modes never changes what valid markup means |
| An unknown filter in ``SyntaxMode/strict`` | a ``LiquidError/Kind/undefinedFilter`` error when the template is parsed | ignored: the filter returns its input, unless the host asks for strict filters when it renders | a misspelt filter is reported with its location when the template is saved, instead of silently doing nothing; ``SyntaxMode/lax`` keeps Shopify's behaviour |
| A `self` object outside the template | a filter of the host's reads nothing from it, nor does one kept after its scope ends or passed to another render | reads its scope wherever it is | the scopes live in the render's own state, which no other code reaches; a host filter that needs a variable takes it as an argument |
| A `cycle` group named by a value | groups are told apart by the value's type and text | groups are told apart by the value itself | equal-looking arrays, objects and drops share a group here; this needs no hashing of arbitrarily large values |
