# Syntax modes

Choose how strictly templates are parsed: reject every mistake, recover from it the way Shopify does, or recover and report it.

## Overview

Shopify Liquid has two parsers: a strict one, and a lax one that recovers from malformed markup by reading it with regular expressions. Most templates written for Shopify have only ever been read by the lax parser, so they may contain markup the strict grammar rejects. ``SyntaxMode`` picks the behaviour:

| Mode | Malformed markup | Undefined filter | Recorded in ``Template/warnings`` |
|---|---|---|---|
| ``SyntaxMode/strict`` (default) | throws ``LiquidError/Kind/syntax`` | throws ``LiquidError/Kind/undefinedFilter`` | nothing |
| ``SyntaxMode/warn`` | recovered | kept; returns its input | each recovery and each undefined filter |
| ``SyntaxMode/lax`` | recovered | kept; returns its input | nothing |

### Strict

The default. Every mistake is an error with its location, so a template is checked when it is saved rather than when it is shown. Use it for templates people write against your application today.

```swift
let strict = Environment()

do {
    _ = try strict.parse("{{ page.title | shout }}", name: "page")
} catch let error as LiquidError {
    print(error)
    // Liquid undefined filter error (page:1:17): Undefined filter 'shout'
}
```

### Warn

Recovers exactly as ``SyntaxMode/lax`` does, and records what it recovered from. Each warning is a ``LiquidError`` with the error strict mode would have thrown, so it has a kind, a message and a location. Use it to move existing templates onto strict parsing: accept them, show the warnings, and switch to strict once they are fixed.

```swift
let warn = Environment(syntax: .warn)
let template = try warn.parse(
    """
    {{ page.title page.subtitle }}
    {% for section in page.sections limit 3 %}{{ section.heading }}{% endfor %}
    """,
    name: "page"
)

for warning in template.warnings {
    print(warning)
}
// Liquid syntax error (page:1:15): Expected the end of the markup but found 'page'
// Liquid syntax error (page:2:39): Expected ':' but found '3'
```

### The warnings cap

A template keeps its first 100 warnings in ``Template/warnings``. Past that, warnings are only counted, in ``Template/omittedWarningCount``, so a template with one mistake per line cannot make the parser store a warning per line.

```swift
let sloppy = String(repeating: "{{ page.title page.subtitle }}\n", count: 250)
let checked = try warn.parse(sloppy, name: "sloppy")
// checked.warnings.count is 100, checked.omittedWarningCount is 150
```

### Lax

Recovers silently, as Shopify's default parser does. Use it when templates must behave exactly as they do on Shopify.

```swift
let lax = Environment(syntax: .lax)
let recovered = try lax.parse("{{ page.title page.subtitle }}", name: "page")
// recovered.warnings is empty
```

### How lax recovery works

Lax recovery follows Shopify's Ruby implementation. Where the strict grammar fails, the parser reads the markup with byte-level equivalents of the regular expressions Shopify's lax parser uses: in `{{ page.title page.subtitle }}` it takes the first fragment, `page.title`, and drops the rest, as Ruby does. Those scanners run in time linear in the markup, so a hostile template cannot make recovery slow.

Recovery has the same limits as Shopify's:

- Markup the lax expressions cannot read either is still an error in every mode, such as an `if` whose condition ends in `and`, or a `render` whose partial name is not quoted.
- Unknown tags, unclosed blocks and unterminated `{{` or `{%` are errors in every mode.
- Shopify reads `case`, `when`, `assign`, `capture`, `cycle`, `tablerow`, `include` and `render` with its lax expressions even in strict mode, so this library does too; ``SyntaxMode/warn`` still records what the strict grammar would have rejected. A `render` whose partial name is not quoted is still an error, because the lax expression rejects it too.
- A breached limit is never recovered from.
