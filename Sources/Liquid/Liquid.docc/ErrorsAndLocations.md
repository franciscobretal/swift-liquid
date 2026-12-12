# Errors and locations

Understand what a ``LiquidError`` reports, match on it, and point a person at the line to fix.

## Overview

Every failure the library reports is a ``LiquidError`` with three parts:

- ``LiquidError/kind``: what category of problem it is, for your code to match on.
- ``LiquidError/message``: an explanation for a person.
- ``LiquidError/location``: where in the template, when the problem has a place.

Its `description` puts the three together: `Liquid syntax error (docs/page:3:5): 'if' tag was never closed`.

### Kinds

| Kind | Raised when |
|---|---|
| ``LiquidError/Kind/syntax`` | the template is not valid Liquid |
| ``LiquidError/Kind/undefinedFilter`` | a template uses a filter the environment does not define, in ``SyntaxMode/strict`` |
| ``LiquidError/Kind/limitExceeded(_:)`` | a limit in ``LiquidLimits`` was breached; the ``LimitKind`` names which |
| ``LiquidError/Kind/argument`` | a value cannot be used: a custom tag whose name is taken, a ``RenderOptions/utcOffset`` out of range, or, while rendering, a value a tag cannot use, such as a string compared with a number by `<`, or a filter argument, such as `slice: "two"` |
| ``LiquidError/Kind/render`` | rendering failed for another reason, such as a partial that cannot be found, arithmetic that overflows, a filter dividing by zero, or an error thrown by your own filter |
| ``LiquidError/Kind/undefinedVariable`` | a missing variable was read in ``UndefinedMode/strict`` |

New kinds may be added before 1.0, so a `switch` over them needs a `default` branch:

```swift
func summary(of error: LiquidError) -> String {
    switch error.kind {
    case .syntax, .undefinedFilter:
        "The template has a mistake at \(error.location?.description ?? "an unknown place")."
    case .limitExceeded(let limit):
        "The template is too large or too complex (\(limit.rawValue))."
    default:
        "The template could not be used."
    }
}
```

### Locations

A ``TemplateLocation`` holds the template's name as you passed it to ``Environment/parse(_:name:)``, a line and a column counted from 1, and the byte offset from the start of the source.

```swift
let environment = Environment()
let source = "<h1>{{ page.title }}</h1>\n<p>{{ page.summary | }}</p>"

do {
    _ = try environment.parse(source, name: "docs/page")
} catch let error as LiquidError {
    if let location = error.location {
        print(location.templateName, location.line, location.column, location.offset)
        // docs/page 2 22 47
    }
}
```

Columns count Unicode scalars, so a line holding `é` before the problem is off by one character, not by two bytes. Offsets count UTF-8 bytes, for slicing the source's `utf8` view.

The parser works with byte offsets and works out a line and column only when it reports something, so a template that parses cleanly never pays for locations.

An error that concerns the template as a whole has no location: a source larger than ``LiquidLimits/maxSourceBytes`` fails before any of it is read.

### Errors from custom tags

A ``LiquidTag`` parses its markup with a ``TagParser``, whose ``TagParser/location`` is where the tag starts. Throw a ``LiquidError`` with that location, and the person reading it is pointed at the right line:

```swift
struct TableOfContentsTag: LiquidTag {
    static let name = "toc"

    struct Node: LiquidNode {
        let depth: Int

        func render(into context: inout RenderContext) throws {
            try context.write(.safe("<ol data-depth=\"\(depth)\"></ol>"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let words = parser.markup.split(separator: " ")
        guard words.isEmpty || (words.count == 1 && Int(words[0]) != nil) else {
            throw LiquidError(
                kind: .syntax, message: "toc takes a heading depth, such as {% toc 2 %}", location: parser.location)
        }
        return Node(depth: words.first.flatMap { Int($0) } ?? 3)
    }
}
```

The errors the parser's own methods throw, and those of ``TagParser/syntaxError(_:)``, are located where the parser had read to. A ``LiquidError`` thrown without a location gets the tag's, and any other error becomes a ``LiquidError/Kind/syntax`` error there. The same holds while rendering: an error a ``LiquidNode`` throws from ``LiquidNode/render(into:)`` is located at its tag, and any other error becomes a ``LiquidError/Kind/render`` error there.

```swift
let withTags = try Environment(tags: [TableOfContentsTag.self])
do {
    _ = try withTags.parse("<nav>\n  {% toc deep %}\n</nav>", name: "docs/layout")
} catch let error as LiquidError {
    print(error)
    // Liquid syntax error (docs/layout:2:3): toc takes a heading depth, such as {% toc 2 %}
}
```

A custom tag's name must be a word of letters, digits and underscores, used by no other tag, and not the name of a standard tag or of one of its delimiters such as `else` or `endif`. The same goes for a ``LiquidBlock``'s end tag, and its clauses may be named `else`, `elsif` or `when` but not after any other tag. ``Environment/init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)-(_,_,_,_,_,[LiquidTag.Type],_,_)`` throws ``LiquidError/Kind/argument`` otherwise.

### Messages that follow Shopify

Where Shopify Liquid reports the same problem, the message uses Shopify's wording, so people who know Shopify's errors recognize them. Those messages are a stable contract. They include:

| Message | When |
|---|---|
| `'if' tag was never closed` | a block reaches the end of the template |
| `'endunless' is not a valid delimiter for if tags. use endif` | a block is closed by the wrong end tag |
| `Unknown tag 'name'` | a tag that is not standard and not registered |
| `Variable '{{' was not properly terminated with '}}'` | an unterminated output |
| `Tag '{%' was not properly terminated with '%}'` | an unterminated tag |
| `Syntax Error in 'assign' - Valid syntax: assign [var] = [source]` | a malformed `assign`; `capture`, `cycle` and `tablerow` have the same form, and `tablerow`'s names the tag `'table_row loop'`, as Shopify's does |
| `For loops require an 'in' clause` | a `for` without `in` |
| `Syntax error in tag 'render' - Template name must be a quoted string` | a `render` whose name is not quoted |

Messages Shopify has no equivalent for, such as those about expressions (`Expected the end of the markup but found 'page'`) and limits, may be reworded in any release. Match on ``LiquidError/kind`` and ``LiquidError/location``, never on the text of a message.
