# Analysis

Find out what a template reads and uses before you render it or accept it.

## Overview

A template written by someone else can read any variable, apply any filter and render any partial. ``Template/analyze(followingPartials:)`` tells you which, without rendering: the variables it reads, global or set by the template itself, the filters and tags it uses, and the partials it names with the arguments it passes. Use it to load only the data a template needs, to reject a template that reads something it should not, or to check that every partial receives what it expects.

```swift
let source =
    "{% assign title = article.title | upcase %}<h1>{{ title }}</h1>"
    + "{% render 'byline', author: article.author %}"
let template = try Environment().parse(source)
let analysis = template.analyze()
let globals = analysis.globals.map(\.lookup.description)
// globals == ["article.title", "article.author"]
let locals = analysis.locals.map(\.lookup.description)
// locals == ["title"]
let filters = analysis.filters.map(\.name)
// filters == ["upcase"]
let partials = analysis.partials.map(\.name)
// partials == ["byline"]
```

Every entry has a ``TemplateLocation``: a variable is located at the tag or output that reads it, a filter at its name. Lists are in the order the template reaches their entries, and an entry is listed once however often it is reached. Analysis does not change the template, adds nothing to rendering, and can run on any number of tasks at once.

### Variables

A ``VariableReference`` holds a ``VariableLookup``: the variable and each key read after it, as ``PathComponent`` values. Its description is the path as a template could write it, such as `product.images[0].src`. A key computed when rendering, as in `pages[handle]`, is ``PathComponent/dynamic`` and written `[…]`; the variables it is computed from are listed as reads of their own.

A read is global when the host must pass the variable to ``Template/render(_:)``, and local when the template set it before the read. The rules are Shopify's:

- `assign` and `capture` set a variable in the template's outermost scope, wherever they are, so it is local in everything after them, inside or outside the block that holds them. A read before the assignment is global, as it reads the global when rendering. The value of an `assign` is read before its variable is set.
- A variable assigned in one branch of an `if` is local after the `if`, whichever branch runs.
- `for` and `tablerow` make their loop variable and their loop object, `forloop` or `tablerowloop`, local in their body only: not in the collection, not in `else`, not after the loop.
- `increment` and `decrement` start a counter from the global of the same name, so the first one for a name reads that global; later reads of the name are local.
- `render` gives its partial a scope of its own, holding its arguments and the variable its `with` or `for` value is bound to, plus `forloop` for `for`. Anything else the partial reads is global: it does not see the caller's variables, and what it assigns does not leave it.
- `include` shares the caller's scope. Its arguments and bound variable are local inside it, the caller's variables are visible, and what it assigns is local after it. Without `with` or `for`, `include` reads the variable named like the partial.
- A lookup whose variable is computed, as in `[name]`, may read a global, so it is listed as one.

### Partials

Each `render` and `include` is a ``PartialReference``: its ``PartialReference/Kind``, its name, or `nil` for a name `include` computes when rendering, its `with` or `for` value, its `as` alias, and its arguments. Values are ``ExpressionSummary`` values, which say what kind of expression was passed, its filters and the variables it reads, so a host can check them against what the partial declares:

```swift
let expected: [String: Set<String>] = ["product-card": ["product", "show_price"]]
let template = try Environment().parse(
    "{% for product in collection.products %}{% render 'product-card', product: product, show_vendor: true %}"
        + "{% endfor %}")
let unexpected = template.analyze().partials.flatMap { partial in
    partial.arguments.filter { !(expected[partial.name ?? ""] ?? []).contains($0.name) }.map(\.name)
}
// unexpected == ["show_vendor"]
```

### Following partials

With `followingPartials: true`, analysis loads each partial named by a literal from the environment's ``PartialSource`` and analyses it where it is rendered, in the scope it renders in. Its entries are located in the partial, under the name it was loaded by, so a host can tell which template reads what:

```swift
struct Snippets: PartialSource {
    let sources: [String: String]

    func partial(named name: String) throws -> PartialContent? {
        sources[name].map(PartialContent.source)
    }
}

let snippets = Snippets(sources: ["byline": "By {{ author.name }} on {{ site.name }}"])
let page = try Environment(partials: snippets).parse(
    "{% render 'byline', author: article.author %}", name: "article")
let followed = page.analyze(followingPartials: true)
let reads = followed.variables.map { read in
    "\(read.location.templateName): \(read.lookup) \(read.isGlobal ? "global" : "local")"
}
// reads == ["article: article.author global", "byline: author.name local", "byline: site.name global"]
```

The source is asked once for each name. A `render` partial reached again is analysed again only when it receives other arguments; an `include` is analysed each time, because what it sees depends on its caller's scope. A partial that renders itself, directly or through others, is not entered again while it is being analysed.

Analysis never throws. A partial it cannot follow is listed in ``TemplateAnalysis/problems`` as an ``AnalysisProblem``, located at the tag that names it, and the rest of the analysis goes on:

| ``AnalysisProblem/Kind`` | When |
|---|---|
| ``AnalysisProblem/Kind/partialNotFound`` | The environment has no partial source, or the source returned `nil` |
| ``AnalysisProblem/Kind/partialFailed`` | The source threw, or the partial does not parse; ``AnalysisProblem/error`` holds the error |
| ``AnalysisProblem/Kind/dynamicPartialName`` | `include` computes the partial's name when rendering |
| ``AnalysisProblem/Kind/limitExceeded(_:)`` | Following the partial would pass a limit |

An empty list of problems means the analysis saw every partial the template can render. When it is not empty, treat the analysis as incomplete: a host that rejects templates reading unknown globals should reject one it could not fully analyse.

Following partials is bounded by the environment's ``LiquidLimits``, so a template whose partials name each other many times over cannot make analysis run away. Partials nest at most ``LiquidLimits/maxPartialDepth`` deep. Each step of the walk, entering or leaving a node or changing a scope, scores a point, as do each 32 bytes of text, each call to the partial source and each 4 bytes of partial source parsed, and once the score reaches ``LiquidLimits/maxRenderScore`` no further partial is followed. The template itself is always analysed in full: its size is bounded by ``LiquidLimits/maxSourceBytes`` when it is parsed. Analysis walks the syntax tree on a stack of its own, so neither deep nesting nor long chains of partials use more native stack.

### Custom tags

A custom tag takes part in analysis with no work from you. Its parsers record every expression they return and every body of a block, and by default analysis reads every expression and analyses every body, with its filters, tags and partials. The default cannot know what only your node knows: that it assigns a variable, or renders a body with variables of its own. Implement ``LiquidNode/analyze(into:)`` to say so, with the same names your ``LiquidNode/render(into:)`` uses:

```swift
struct RememberTag: LiquidTag {
    static let name = "remember"

    struct Node: LiquidNode {
        let variable: String
        let value: LiquidExpression

        func render(into context: inout RenderContext) throws {
            try context.assign(try context.evaluate(value), to: variable)
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.read(value)
            analysis.assign(variable)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard let variable = parser.parseWord(), parser.consume("=") else {
            throw parser.syntaxError("Expected 'remember name = value'")
        }
        return Node(variable: variable, value: try parser.parseFilteredExpressionToEnd())
    }
}
```

```swift
let remembering = try Environment(tags: [RememberTag.self])
    .parse("{% remember greeting = user.first_name | prepend: 'Hi ' %}{{ greeting }}")
let remembered = remembering.analyze()
let globalReads = remembered.globals.map(\.lookup.description)
// globalReads == ["user.first_name"]
let localReads = remembered.locals.map(\.lookup.description)
// localReads == ["greeting"]
```

A ``NodeAnalysis`` takes its steps in order, as rendering does: ``NodeAnalysis/read(_:)``, ``NodeAnalysis/assign(_:)``, ``NodeAnalysis/analyze(_:with:)`` and ``NodeAnalysis/analyzeRecordedParts()``, the default. An expression or body you leave out is analysed after your steps as the default would, so an implementation adds meaning but cannot hide part of a template.

### Writing your own checks

For a check analysis does not make, walk the syntax tree with a ``TemplateVisitor``. ``Template/walk(_:)`` calls ``TemplateVisitor/visit(_:)`` for each ``SyntaxNode`` in source order, before its children, and ``TemplateVisitor/leave(_:)`` after them. A node shows its ``SyntaxNode/Kind``, its name, its location, the expressions it evaluates and, for a custom tag, your own node in ``SyntaxNode/customNode``. A block's clauses, such as `elsif`, `else` and `when`, are child nodes of kind ``SyntaxNode/Kind/clause`` holding their branch:

```swift
struct FilterBan: TemplateVisitor {
    let banned: Set<String>
    var violations: [String] = []

    mutating func visit(_ node: SyntaxNode) -> VisitAction {
        for expression in node.expressions {
            for filter in expression.filters where banned.contains(filter) {
                violations.append("\(filter) at \(node.location)")
            }
        }
        return .visitChildren
    }
}

var ban = FilterBan(banned: ["url_decode"])
try Environment().parse("{% if page %}\n{{ page.query | url_decode }}{% endif %}", name: "search").walk(&ban)
// ban.violations == ["url_decode at search:2:1"]
```

The syntax tree is internal, so that it can change without breaking hosts: a ``SyntaxNode`` shows a stable view of it, and its enumerations may gain cases. A walk covers one template; it does not follow partials or track scopes, which ``Template/analyze(followingPartials:)`` does.

## Topics

### Analysing a template

- ``Template/analyze(followingPartials:)``
- ``TemplateAnalysis``
- ``VariableReference``
- ``VariableLookup``
- ``PathComponent``
- ``FilterReference``
- ``TagReference``
- ``PartialReference``
- ``ExpressionSummary``
- ``AnalysisProblem``

### Custom tags

- ``LiquidNode/analyze(into:)``
- ``NodeAnalysis``

### Walking the syntax tree

- ``Template/walk(_:)``
- ``TemplateVisitor``
- ``SyntaxNode``
- ``VisitAction``
