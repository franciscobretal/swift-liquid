# Extending

Add your own filters, tags, blocks, drops and partial sources, and keep every template within its limits.

## Overview

The engine knows the standard Liquid language and nothing about your application. What belongs to your application, such as a filter that formats your prices, a tag that writes your site's name or an object read from your database, you add through five extension points, all configured once on an ``Environment``:

| Extension | What it adds | Registered with |
|---|---|---|
| ``Filter`` | `{{ value \| name: argument }}` | `Environment(filters:)` |
| ``LiquidTag`` | `{% name markup %}` | `Environment(tags:)` |
| ``LiquidBlock`` | `{% name markup %}…{% endname %}`, its body parsed or kept as written | `Environment(tags:)` |
| ``LiquidDrop`` | an object read key by key | the values you render with |
| ``PartialSource`` | the partials `render` and `include` name | `Environment(partials:)` |

Extensions are `Sendable` values and types, because one environment parses, and one template renders, from many tasks at once. They run inside a render's limits: whatever a custom tag does through its ``RenderContext`` is counted as the standard tags' work is, so a template that uses your extensions is bounded as any other.

### Custom filters

A filter is a function of the value on its left and its arguments:

```swift
let shout = Filter(name: "shout") { input, _ in
    guard case .string(let text) = input else {
        return input
    }
    return .string(text.uppercased())
}
let environment = Environment(filters: [shout])
let output = try environment.parse("{{ product.title | shout }}").render(["product": ["title": "Hat"]])
// output == "HAT"
```

A filter with a standard filter's name replaces the standard one, as Shopify lets an application replace a filter; when two of your filters share a name, the last one wins. <doc:Filters> describes arguments, errors and the ``FilterContext``.

A filter that needs more than its input and arguments, such as the reader's locale, reads it from ``FilterContext/registers``, which you pass per render in ``RenderOptions/registers``:

```swift
let greet = Filter(name: "greet") { input, _, context in
    let greeting = context.registers["greeting"] as? String ?? "Hello"
    guard case .string(let name) = input else {
        return input
    }
    return .string("\(greeting), \(name)")
}
let template = try Environment(filters: [greet]).parse("{{ user.name | greet }}")
let options = RenderOptions(registers: ["greeting": "Bonjour"])
let greeting = try template.render(["user": ["name": "Ada"]], options: options)
// greeting == "Bonjour, Ada"
```

A filter's result is counted as the standard filters' results are: a value larger than ``LiquidLimits/maxAssignBytes`` fails the render, and its size counts towards the render score.

### Custom tags

A custom tag is a type with a name and a static ``LiquidTag/parse(_:)`` function, which reads the tag's markup and returns a ``LiquidNode``. The node is kept in the template and renders each time the template does:

```swift
struct ShoutTag: LiquidTag {
    static let name = "shout"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        ShoutNode(value: try parser.parseFilteredExpressionToEnd())
    }
}
```

```swift
struct ShoutNode: LiquidNode {
    let value: LiquidExpression

    func render(into context: inout RenderContext) throws {
        guard case .string(let text) = try context.evaluate(value) else {
            return
        }
        try context.write(.string(text.uppercased()))
    }
}
```

An environment with custom tags is made with the throwing initialiser, which checks their names:

```swift
let environment = try Environment(tags: [ShoutTag.self])
let template = try environment.parse("{% shout product.title | append: '!' %}")
let output = try template.render(["product": ["title": "Hat"]])
// output == "HAT!"
```

Parse everything you can when the tag is parsed, and keep the result in the node: rendering then only evaluates. A node is immutable and shared by every render of the template; what changes during a render belongs in the context.

### Reading markup

A ``TagParser`` reads the markup from left to right, the way the standard tags read theirs: ``TagParser/parseExpression()`` reads a literal, a variable path or a range; ``TagParser/parseFilteredExpressionToEnd()`` reads the rest as an output's `value | filters`; ``TagParser/parseConditionToEnd()`` reads the rest as an `if` condition; ``TagParser/parseKeywordArgument()``, ``TagParser/parseWord()`` and ``TagParser/consume(_:)`` read `name: value` arguments, words and punctuation:

```swift
// {% paginate collection.products by 12 %}
let items = try parser.parseExpression()
guard parser.consume("by") else {
    throw parser.syntaxError("Expected 'by' in paginate")
}
let pageSize = try parser.parseExpression()
try parser.expectEnd()
```

Methods that read something only if it comes next, ``TagParser/consume(_:)``, ``TagParser/parseWord()`` and ``TagParser/parseKeywordArgument()``, read nothing when it does not; the others read or throw. A loop over the markup must therefore read something on every turn, or throw:

```swift
// {% labels 'sale', 'new', product.type %}
var labels = [try parser.parseExpression()]
while !parser.isAtEnd {
    guard parser.consume(",") else {
        throw parser.syntaxError("Expected ',' between labels")
    }
    labels.append(try parser.parseExpression())
}
```

A loop that forgets to, and turns without reading, is ended rather than left to spin: after 16 turns in the same place, ``TagParser/isAtEnd`` answers `true`, and ``TagParser/expectEnd()`` then reports the markup left over.

The parser follows the environment's ``SyntaxMode``, its limits and its filters. In ``SyntaxMode/strict`` markup Shopify's strict grammar rejects, an undefined filter, or markup left after ``TagParser/expectEnd()`` is an error. In ``SyntaxMode/lax`` and ``SyntaxMode/warn`` the parser recovers as Shopify's lax parser does, and ``SyntaxMode/warn`` records each problem in ``Template/warnings``. ``TagParser/warn(_:)`` records a problem of your own the same way, for markup your tag accepts but that is probably a mistake; it does nothing in the other modes. Expressions nest within ``LiquidLimits/maxParseDepth``.

Its errors, and those of ``TagParser/syntaxError(_:)``, are located where the parser had read to. A ``LiquidError`` you throw without a location gets the tag's, and any other error becomes a ``LiquidError/Kind/syntax`` error at the tag, whose message is the error's `String(describing:)`. That message reaches whoever reads the template's errors, often its author: throw a ``LiquidError`` with a message written for them rather than an error that describes your internals. <doc:ErrorsAndLocations> has an example.

### Custom blocks

A block is a tag with a body, closed by `end` and its name. It conforms to ``LiquidBlock`` and may divide its body with clauses, the way `else` divides an `if`:

```swift
struct RepeatBlock: LiquidBlock {
    static let name = "repeat"
    static let clauseNames: Set<String> = ["else"]

    struct Node: LiquidNode {
        let count: LiquidExpression
        let body: LiquidBody
        let otherwise: LiquidBody?

        func render(into context: inout RenderContext) throws {
            guard case .int(let count) = try context.evaluate(self.count), count > 0 else {
                if let otherwise {
                    try context.render(otherwise)
                }
                return
            }
            for index in 1...count {
                guard try context.renderIteration(body, with: ["index": .int(index)]) else { break }
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let count = try parser.parseExpression()
        try parser.expectEnd()
        guard parser.clauses.count <= 1 else {
            throw parser.clauses[1].parser.syntaxError("repeat takes one else")
        }
        return Node(count: count, body: parser.body, otherwise: parser.clauses.first?.body)
    }
}
```

```swift
let environment = try Environment(tags: [RepeatBlock.self])
let template = try environment.parse("{% repeat 3 %}{{ index }}{% else %}none{% endrepeat %}")
let output = try template.render()
// output == "123"
```

The parser reads the body as it reads the rest of the template, on its own stack and within ``LiquidLimits/maxParseDepth``, and calls ``LiquidTag/parse(_:)`` when it reaches the end tag. ``TagParser/body`` is the body up to the first clause, and each of ``TagParser/clauses`` has its own markup, read with the same methods, and the body after it. A tag in the body that is neither one of the block's clauses nor its end tag, and is not a tag the environment knows, is a syntax error, worded as Shopify words it.

A node renders a body with ``RenderContext/render(_:with:)``, as often as it needs, with variables of its own that only the body sees. ``RenderContext/capture(_:with:)`` renders a body into a value instead, as `capture` does.

A `{% break %}` or `{% continue %}` in a body is held in ``RenderContext/interrupt``, and no more bodies render while it is set. A block that is not a loop leaves it there, and it reaches the enclosing `for` when the node returns. A block that loops, like `repeat`, renders each iteration with ``RenderContext/renderIteration(_:with:)``, which counts the iteration, consumes a `continue`, and returns `false` on a `break`, which it consumes too, so that `break` ends the `repeat` and not a `for` around it, as in `for`.

Like the standard blocks, a block whose bodies are all blank, holding only whitespace and tags that write nothing such as `assign`, lets an enclosing `if`, `unless`, `case` or `for` leave out the whitespace around it, as in Shopify. A tag without a body never does.

### Blocks that keep their body as written

A block whose body is not Liquid, such as code to show or a script to pass through, keeps it as written, as `raw` does, when its ``LiquidBlock/bodyIsVerbatim`` is `true`. Its parser reads the body as ``TagParser/verbatimBody``:

```swift
struct HighlightBlock: LiquidBlock {
    static let name = "highlight"
    static let bodyIsVerbatim = true

    struct Node: LiquidNode {
        let language: LiquidExpression
        let code: String

        func render(into context: inout RenderContext) throws {
            try context.write(.safe("<pre class=\"language-"))
            try context.write(try context.evaluate(language))
            try context.write(.safe("\">"))
            try context.write(.string(code))
            try context.write(.safe("</pre>"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        // {% highlight 'liquid' %}{{ product.title }}{% endhighlight %}
        let language = try parser.parseExpression()
        try parser.expectEnd()
        let code = parser.verbatimBody ?? ""
        // code == "{{ product.title }}"
        return Node(language: language, code: code)
    }
}
```

```swift
let environment = try Environment(tags: [HighlightBlock.self])
let template = try environment.parse("{% highlight 'liquid' %}{{ product.title }}{% endhighlight %}")
let output = try template.render()
// output == "<pre class=\"language-liquid\">{{ product.title }}</pre>"
```

The body runs from the opening tag to the first end tag, found where Shopify's `raw` finds `endraw`, in time linear in its length: tags and outputs in it are text, and are neither parsed nor checked. A block of the same name inside it does not nest; its end tag closes the body. A `-` on the end tag trims the text after it, not the body, as with `raw`. The opening tag's markup is read with the parser as for any tag. A verbatim block has no clauses, takes no level of ``LiquidLimits/maxParseDepth``, and is blank only when its body is empty, as `raw` is. The environment reads ``LiquidBlock/bodyIsVerbatim`` and ``LiquidBlock/clauseNames`` once, when the block is registered. Inside `{% liquid %}`, where a tag has no body of text, a verbatim block is never closed, as `raw` is not, and inside `{% comment %}` its end tag is not looked for, since Shopify's `comment` skips only `raw` bodies.

``TagParser/body`` holds the same text as a body, one piece of text or, when the body is empty, nothing, so that ``RenderContext/render(_:with:)`` writes it as it is, unescaped as any template text is, and template analysis sees text in it: no variables, filters or tags.

### What a node can do

Everything a node does during a render goes through its ``RenderContext``, and is counted against the render's ``LiquidLimits``:

| Operation | Counted as |
|---|---|
| ``RenderContext/evaluate(_:)`` | a node, plus the filters it calls; undefined variables follow the ``UndefinedMode`` |
| ``RenderContext/scopedVariable(named:)`` | a node, plus what reading the variable counts |
| ``RenderContext/write(_:)`` | a node, plus the text against ``LiquidLimits/maxOutputBytes`` and the render score; escaped as `{{ }}` is |
| ``RenderContext/assign(_:to:)`` | a node, plus the value against ``LiquidLimits/maxAssignBytes`` |
| ``RenderContext/render(_:with:)`` | a node, even when an interrupt keeps the body from rendering, plus two levels of nesting while it renders |
| ``RenderContext/capture(_:with:)`` | as `render`, plus the text against ``LiquidLimits/maxAssignBytes`` |
| ``RenderContext/renderIteration(_:with:)`` | an iteration, plus what `render` counts |
| ``RenderContext/countIteration()`` | an iteration against ``LiquidLimits/maxLoopIterations`` |
| ``RenderContext/renderPartial(named:with:)`` | a node, plus what `{% render %}` counts: the partial's name and each variable's, the partial against ``LiquidLimits/maxPartialDepth``, its source against the render score when it is parsed, and one level of nesting more than `render` takes |

The deadline is checked as the render score grows, so a node that keeps calling its context stops at the deadline too. Code of your own that runs without calling the context is not counted: a node that loops over something sized by the template calls ``RenderContext/countIteration()`` once per iteration.

The first error an operation throws fails the render, even if the node catches it. An error the node throws itself fails the render at the tag: a ``LiquidError`` without a location gets the tag's, and any other error becomes a ``LiquidError/Kind/render`` error there, with its `String(describing:)` as the message, which the template's author may read.

Let the context's errors propagate. After the first one every operation throws it again at once, without counting anything, so a loop that catches them, as `while true { try? context.render(body) }` does, is no longer bounded by the score or the deadline and never ends.

Under ``OutputEscaping/html``, ``RenderContext/capture(_:with:)`` returns ``LiquidValue/safe(_:)`` text, because what it captured was escaped as it was written. Write it as it is, or keep it in a value; text you build by joining it with text of your own must escape what you add, or it is written unescaped.

A context cannot be copied or kept: it exists only while the node renders, and a node holds nothing between renders. State that tags share during one render goes in registers, which start with the host's ``RenderOptions/registers``:

```swift
struct SiteNameTag: LiquidTag {
    static let name = "site_name"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            let name = context[register: "site_name"] as? String ?? ""
            try context.write(.string(name))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return Node()
    }
}
```

```swift
let site = try Environment(tags: [SiteNameTag.self]).parse("<title>{% site_name %}</title>")
let title = try site.render(options: RenderOptions(registers: ["site_name": "Example"]))
// title == "<title>Example</title>"
```

A partial rendered with `render` reads its caller's registers, and what it sets in them stays inside it. Templates cannot read registers.

### Rendering partials

A tag can render a partial from the environment's ``PartialSource``, as a component or layout tag does, with ``RenderContext/renderPartial(named:with:)``:

```swift
struct ProductCardTag: LiquidTag {
    static let name = "product_card"

    struct Node: LiquidNode {
        let product: LiquidExpression

        func render(into context: inout RenderContext) throws {
            let product = try context.evaluate(self.product)
            try context.renderPartial(named: "product-card", with: ["product": product, "size": .int(2)])
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.renderPartial(named: "product-card", arguments: [("product", product)], variables: ["size"])
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let product = try parser.parseExpression()
        try parser.expectEnd()
        return Node(product: product)
    }
}
```

```swift
struct Cards: PartialSource {
    func partial(named name: String) throws -> PartialContent? {
        name == "product-card" ? .source("<li>{{ product.title }} ({{ size }})</li>") : nil
    }
}

let environment = try Environment(tags: [ProductCardTag.self], partials: Cards())
let template = try environment.parse("<ul>{% product_card product %}</ul>")
let html = try template.render(["product": ["title": "Mug"]])
// html == "<ul><li>Mug (2)</li></ul>"
let analysis = template.analyze(followingPartials: true)
// analysis.partials.map(\.name) == ["product-card"]
// analysis.globals.map(\.lookup.description) == ["product"]
```

The partial renders as `{% render %}` renders one, in a scope of its own: it sees the variables the node passes and the globals, and nothing the template assigned; what it assigns, counts and sets in registers stays inside it, a `{% break %}` in it ends only the partial, and it cannot use `include`. It is loaded through the render's partial cache, so a name `render` already loaded is not asked for again, and it is counted as a `render` partial is, against ``LiquidLimits/maxPartialDepth`` and the nesting limit, with its output, score and loops in the render's. An error in it is located in the partial; one in finding it, at the node's tag. A block renders its body first, with ``RenderContext/capture(_:with:)``, to pass it to a layout partial as a variable.

Analysis cannot run the node, so the node tells it about the partial in ``LiquidNode/analyze(into:)``: ``NodeAnalysis/renderPartial(named:arguments:variables:)`` lists the partial in ``TemplateAnalysis/partials`` as a `render` reference located at the tag, with the arguments whose values are expressions of the tag, and analysis follows it in the scope the node renders it in. A tag that reads the partial's name from its markup knows it when it parses only when the template wrote it as a literal, which ``LiquidExpression/literalValue`` tells; for a name computed when rendering, pass `nil`, and the analysis reports it as it reports `{% include handle %}`.

### Analysis

``Template/analyze(followingPartials:)`` sees inside custom tags without work from you: it reads every expression your tag's parsers returned and analyses every body. A node that assigns a variable, or renders a body with variables of its own, says so in ``LiquidNode/analyze(into:)``, so that analysis knows those reads are local. <doc:Analysis> shows how.

### Names

A custom tag's name is a word of letters, digits and underscores. It may not be the name of a standard tag or one of their delimiters, such as `if`, `else` or `endif`, nor the name of another custom tag; a block's end tag follows the same rules. A block's clauses may reuse the standard clauses `else`, `elsif` and `when`, but no other tag's name. ``Environment/init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)-(_,_,_,_,_,[LiquidTag.Type],_,_)`` throws ``LiquidError/Kind/argument`` for a name that breaks these rules, because a tag with it could never be reached or would silently change what a template means.

One type can serve several names, as Ruby's `register_tag` allows: pass the tags by name to ``Environment/init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)-(_,_,_,_,_,[String:LiquidTag.Type],_,_)``, and each is registered under the names you give it instead of its own ``LiquidTag/name``:

```swift
let environment = try Environment(tags: ["shout": ShoutTag.self, "yell": ShoutTag.self])
let template = try environment.parse("{% shout 'hi' %} {% yell 'there' %}")
let output = try template.render()
// output == "HI THERE"
```

The tag reads the name it was written with in ``TagParser/name``, and analysis lists it under that name. A block registered under several names is closed by `end` and the name that opened it, and keeps its clauses under each. Every name, and every end tag, follows the rules above.

### Drops

A ``LiquidDrop`` is an object of yours that templates read key by key, without converting it to a ``LiquidValue`` first. <doc:WorkingWithValues> shows one. A drop is synchronous and must not block: it returns what it holds or computes without I/O.

Drops are host code that templates call, so they are bounded as everything else is. Each key a template reads from a drop counts a point of render score, as does each key a filter such as `map`, `where` or `sort` reads from a drop, counted as it is read, so a loop that reads a drop many times stops at ``LiquidLimits/maxRenderScore`` and the deadline. The `self` object, which reads the template's variables by name, is a drop the renderer answers itself: a filter of yours that receives it reads nothing from it, and a custom tag reads variables by name by evaluating an expression such as `self[name]` with ``RenderContext/evaluate(_:)``. What a drop returns is a value like any other: text written counts against ``LiquidLimits/maxOutputBytes``, a value assigned against ``LiquidLimits/maxAssignBytes``, the elements a loop reads from ``LiquidDrop/liquidElements`` against ``LiquidLimits/maxLoopIterations``, and a value nested too deeply, such as a drop whose ``LiquidDrop/toLiquid()`` contains itself, fails the render instead of recursing.

### Partial sources

A ``PartialSource`` turns the names `render` and `include` use into templates. It is asked once per name in each render, may return a template you parsed and cached, and is called synchronously. <doc:Partials> describes it, and the checks a source that reads files must make.

## Topics

### Tags and blocks

- ``LiquidTag``
- ``LiquidBlock``
- ``LiquidNode``
- ``TagParser``
- ``BlockClause``
- ``LiquidExpression``
- ``LiquidBody``
- ``NodeAnalysis``

### Rendering

- ``RenderContext``
- ``LiquidInterrupt``

### Filters, drops and partials

- ``Filter``
- ``FilterContext``
- ``LiquidDrop``
- ``PartialSource``
