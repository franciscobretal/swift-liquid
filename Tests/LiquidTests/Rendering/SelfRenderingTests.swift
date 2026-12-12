import Liquid
import LiquidTestSupport
import Testing

/// `self`, the object whose keys are the variables of the scope it is read in, as Shopify's `SelfDrop`.
@Suite("Rendering self")
struct SelfRenderingTests {
    private let globals: [String: LiquidValue] = [
        "product": ["title": "Shoes", "tags": ["a", "b"]], "key": "product", "article": "Hello", "nothing": .null,
        "products": [["title": "A"], ["title": "B"]],
    ]

    private func render(
        _ source: String, _ globals: [String: LiquidValue]? = nil, partials: [String: String] = [:],
        undefined: UndefinedMode = .lenient
    ) throws -> String {
        let environment = Rendering.environment(undefined: undefined, partials: partials)
        return try Rendering.render(source, globals ?? self.globals, in: environment)
    }

    @Test(arguments: [
        ("{{ self['article'] }}", "Hello"), ("{{ self.article }}", "Hello"), ("{{ self[key].title }}", "Shoes"),
        ("{{ self['product'].tags[1] }}", "b"), ("{{ self.product.tags.size }}", "2"), ("{{ self.missing }}", ""),
        ("{{ self[0] }}", ""), ("{{ self[1.5] }}", ""), ("{{ self[nothing] }}", ""),
        ("{{ self[self['key']].title }}", "Shoes"),
        ("{{ product[self['article']] }}", ""), ("{{ self.self.self.article }}", ""),
        ("{{ ['self'].article }}", "Hello"),
        ("{% assign k = 'article' %}{{ self[k] }}", "Hello"), ("{{ self.nothing }}", ""),
    ])
    func keysReadTheVariablesOfTheScope(source: String, expected: String) throws {
        #expect(try render(source) == expected)
    }

    @Test func sizeFirstAndLastAreVariablesNotCommands() throws {
        #expect(try render("{{ self.size }}|{{ self.first }}|{{ self.last }}") == "||")
        let assigned = "{% assign size = 1 %}{% assign first = 2 %}{% assign last = 3 %}"
        #expect(try render(assigned + "{{ self.size }}{{ self.first }}{{ self.last }}") == "123")
    }

    @Test func aKeyReadsTheInnermostVariableOfItsName() throws {
        #expect(try render("{% assign article = 'local' %}{{ self.article }}") == "local")
        #expect(
            try render("{% for p in products %}{{ self.p.title }}{{ self['forloop'].index }}{% endfor %}") == "A1B2")
        #expect(
            try render("{% for article in products %}{{ self.article.title }}{% endfor %}{{ self.article }}")
                == "ABHello")
        #expect(try render("{% capture c %}{{ self.article }}{% endcapture %}{{ self.c }}") == "Hello")
        #expect(try render("{% increment views %}{% increment views %}{{ self.views }}") == "012")
        let nested =
            "{% for a in (1..2) %}{% for b in (3..4) %}{% for c in (5..6) %}{{ self.a }}{{ self.b }}{{ self.c }};"
        #expect(try render(nested + "{% endfor %}{% endfor %}{% endfor %}") == "135;136;145;146;235;236;245;246;")
    }

    @Test func aCapturedSelfReadsTheScopeAsItIsWhenAKeyIsRead() throws {
        #expect(try render("{% assign s = self %}{% assign later = 'yes' %}{{ s.later }}") == "yes")
        #expect(try render("{% assign s = self %}{% for x in (1..2) %}{{ s.x }}{% endfor %}") == "12")
        #expect(try render("{% for x in (1..2) %}{% assign s = self %}{% endfor %}[{{ s.x }}]") == "[]")
    }

    @Test func aVariableCounterOrGlobalNamedSelfHidesTheObject() throws {
        #expect(try render("{% assign self = 'mine' %}{{ self }}") == "mine")
        #expect(try render("{% assign self = nil %}{{ self }}|{{ self.article }}") == "|")
        #expect(try render("{{ self.key }}|{{ self }}", ["self": ["key": "global"]]) == "global|{\"key\"=>\"global\"}")
        #expect(try render("{% increment self %}{% increment self %}{{ self }}") == "012")
        #expect(try render("{% for self in (1..2) %}{{ self }}{% endfor %}") == "12")
        #expect(try render("{% assign x = 1 %}{{ self.x }}", ["self": .null]) == "1")
        #expect(try render("{% assign x = 1 %}{{ self.x }}", ["self": false]) == "")
    }

    @Test func selfIsWrittenAsShopifysClassName() throws {
        #expect(try render("{{ self }}") == "Liquid::SelfDrop")
        #expect(try render("{% assign s = self %}{{ s }}") == "Liquid::SelfDrop")
        #expect(
            try render("{{ self | escape }}|{{ self | upcase }}|{{ self | url_encode }}")
                == "Liquid::SelfDrop|LIQUID::SELFDROP|Liquid%3A%3ASelfDrop")
        #expect(try render("{% capture c %}{{ self }}{% endcapture %}{{ c | size }}") == "16")
        #expect(
            try render("{{ self | where: 'article' }}|{{ self | where: 'article' | join }}")
                == "Liquid::SelfDrop|Liquid::SelfDrop")
    }

    @Test func selfHasNoSizeElementsOrContents() throws {
        #expect(try render("{% assign size = 9 %}{{ self | size }}|{{ self | first }}|{{ self | last }}") == "0||")
        #expect(try render("{% for v in self %}{{ v }}{% else %}none{% endfor %}") == "none")
        #expect(try render("{% if self contains 'article' %}yes{% else %}no{% endif %}") == "no")
        #expect(try render("{% if self %}truthy{% endif %}{% if self == empty %}empty{% endif %}") == "truthy")
    }

    @Test func selfEqualsOnlyTheSelfOfTheSameScope() throws {
        let partials = ["same": "{% if outer == self %}same{% else %}other{% endif %}"]
        #expect(try render("{% if self == self %}equal{% endif %}") == "equal")
        #expect(try render("{% assign a = self %}{% assign b = self %}{% if a == b %}equal{% endif %}") == "equal")
        #expect(try render("{% if self == 'Liquid::SelfDrop' %}text{% else %}not text{% endif %}") == "not text")
        #expect(try render("{% render 'same', outer: self %}", partials: partials) == "other")
        #expect(try render("{% assign outer = self %}{% include 'same' %}", partials: partials) == "same")
    }

    @Test func standardFiltersReadPropertiesAsVariables() throws {
        #expect(try render("{% assign x = 'X' %}{{ self | map: 'x' | join }}|{{ self | map: 'none' | join }}") == "X|")
        #expect(try render("{{ self | map: 'article' | first }}") == "Hello")
        #expect(
            try render("{{ self | where: 'article', 'Hello' | size }}{{ self | where: 'article', 'no' | size }}")
                == "10")
        #expect(try render("{% for p in products %}{{ self | map: 'p' | map: 'title' | join }}{% endfor %}") == "AB")
        #expect(
            try render("{% for p in products %}{{ self | map: 'forloop' | map: 'index' | join }}{% endfor %}") == "12")
        #expect(try render("{% increment n %}{{ self | map: 'n' | join }}") == "01")
        #expect(try render("{{ self | map: 'self' | first | map: 'article' | join }}") == "Hello")
        #expect(try render("{% assign s = self %}{% assign y = 2 %}{{ s | map: 'y' | join }}") == "2")
    }

    @Test func aFilterReadsSelfFromAGlobalSelfOnlyWhenTheGlobalIsNil() throws {
        #expect(try render("{{ self | map: 'self' | map: 'article' | join }}", ["self": .null, "article": "A"]) == "A")
        let global: [String: LiquidValue] = ["self": "g", "article": "A"]
        #expect(try render("{% assign s = self %}{{ s | size }}", global) == "1")
    }

    @Test func aGlobalWhoseNameIsNotASCIIIsReadByItsBytes() throws {
        let globals: [String: LiquidValue] = ["caf\u{E9}": "precomposed", "article": "Hello"]
        let decomposed = "cafe\u{301}"
        #expect(
            try render("{{ self['caf\u{E9}'] }}|{{ self | map: 'caf\u{E9}' | join }}", globals)
                == "precomposed|precomposed")
        #expect(try render("{{ self['\(decomposed)'] }}|{{ self | map: '\(decomposed)' | join }}", globals) == "|")
        #expect(try render("{{ self | map: 'self' | map: 'article' | join }}", globals) == "Hello")
    }

    @Test func selfInsideACollectionIsInspectedAsShopifysClassName() throws {
        #expect(try render("{{ self | where: 'article' | upcase }}") == "[LIQUID::SELFDROP]")
    }

    @Test func aHostFilterReadsNothingFromSelf() throws {
        let keys = Filter(name: "read_title") { input, _ in
            guard case .drop(let drop) = input else {
                return "not a drop"
            }
            return drop.base.value(for: "article") ?? "nothing"
        }
        let environment = Rendering.environment(filters: [keys])
        #expect(try Rendering.render("{{ self | read_title }}", globals, in: environment) == "nothing")
    }

    @Test func renderGivesItsPartialASelfOfItsOwn() throws {
        let partials = [
            "inner": "{% assign x = 'inner' %}{{ self.x }}|{{ self.article }}|{{ self.y }}",
            "passed": "{% assign x = 'inner' %}{{ outer.x }}|{{ self.x }}|{{ outer | map: 'x' | join }}",
            "named": "{% assign x = 'inner' %}{{ self.x }}|{{ x }}",
            "with": "{{ with.x }}",
        ]
        let outer = "{% assign x = 'outer' %}{% assign y = 'y' %}"
        #expect(try render(outer + "{% render 'inner' %}", partials: partials) == "inner|Hello|")
        #expect(try render(outer + "{% render 'passed', outer: self %}", partials: partials) == "outer|inner|outer")
        #expect(try render(outer + "{% render 'named', self: self %}", partials: partials) == "outer|inner")
        #expect(try render(outer + "{% render 'with' with self %}", partials: partials) == "outer")
        #expect(try render(outer + "{% render 'with' for self %}", partials: partials) == "outer")
        #expect(try render(outer + "{% render 'inner' %}{{ self.x }}", partials: partials) == "inner|Hello|outer")
    }

    @Test func aSelfPassedThroughNestedPartialsReadsItsOwnScope() throws {
        let partials = [
            "one":
                "{% assign a = 2 %}{% assign s2 = self %}{{ outer.a }}/{{ s2.a }}|{% render 'two', outer: outer, middle: s2 %}",
            "two":
                "{% assign a = 3 %}{{ outer.a }}/{{ middle.a }}/{{ self.a }}|{{ outer | map: 'a' | join }}{{ middle | map: 'a' | join }}",
        ]
        let source = "{% assign a = 1 %}{% assign s1 = self %}{{ s1.a }}|{% render 'one', outer: s1 %}"
        #expect(try render(source, partials: partials) == "1|1/2|1/2/3|12")
    }

    @Test func anOuterSelfReadsTheLoopsItsScopeIsIn() throws {
        let partials = [
            "show": "{{ outer.item }}{{ outer.forloop.index }}{{ outer | map: 'forloop' | map: 'index' | join }};"
        ]
        let source = "{% for item in (7..8) %}{% render 'show', outer: self %}{% endfor %}"
        #expect(try render(source, partials: partials) == "711;822;")
    }

    @Test func anOuterSelfReadsTheCountersAndGlobalsOfItsScope() throws {
        let partials = [
            "show": "{% increment n %}{{ outer.n }}|{{ outer.article }}|{{ outer.self.n }}|{{ outer.missing }}"
        ]
        let source = "{% increment n %}{% increment n %}{% render 'show', outer: self %}"
        #expect(try render(source, partials: partials) == "0102|Hello||")
        let globalSelf = ["show": "{{ outer.self }}|{{ outer['self'] }}|{{ outer.self.article }}"]
        #expect(
            try render("{% render 'show', outer: self %}", ["self": .null, "article": "A"], partials: globalSelf)
                == "Liquid::SelfDrop|Liquid::SelfDrop|A")
        #expect(try render("{% render 'show', outer: self %}", [:], partials: globalSelf) == "||")
        let assigned = "{% assign s = self %}{% assign self = 'mine' %}{% render 'show', outer: s %}"
        #expect(try render(assigned, partials: globalSelf) == "mine|mine|")
    }

    /// As in Shopify, where a path step asks the object whether it has the key first: `self` read from a `self`
    /// object is the variable `self`, which reads nothing unless something holds it, and the object only when a
    /// global of nil does.
    @Test func selfReadFromSelfIsTheVariableSelf() throws {
        #expect(try render("{{ self.self.article }}|{{ self['self'] }}|{{ self.self }}") == "||")
        #expect(
            try render("{{ self.self.article }}|{{ self['self'] }}", ["self": .null, "article": "A"])
                == "A|Liquid::SelfDrop")
        #expect(
            try render("{% assign s = self %}{% assign self = 'mine' %}{{ s.self }}|{{ s['self'] }}") == "mine|mine")
        #expect(try render("{% assign s = self %}{% increment self %}{{ s.self }}") == "01")
        #expect(try render("{{ self | map: 'self' | first | map: 'article' | join }}") == "Hello")
        let error = thrownLiquidError { try render("{{ self.self }}", undefined: .strict) }
        #expect(error?.kind == .undefinedVariable)
        #expect(error?.message == "undefined variable self.self")
    }

    @Test func aTablerowsVariablesAreReadThroughSelf() throws {
        let source =
            "{% tablerow p in products cols: 1 %}{{ self.p.title }}{{ self.tablerowloop.col }}{{ self | map: 'tablerowloop' | map: 'row' | join }}{% endtablerow %}"
        #expect(
            try render(source)
                == "<tr class=\"row1\">\n<td class=\"col1\">A11</td></tr>\n<tr class=\"row2\"><td class=\"col1\">B12</td></tr>\n"
        )
    }

    @Test func aNilBoundAsSelfLeavesThePartialsSelfObject() throws {
        let partials = ["p": "[{{ self }}]"]
        #expect(try render("{% render 'p' with nil as self %}", partials: partials) == "[Liquid::SelfDrop]")
        #expect(try render("{% render 'p' with nothing as self %}", partials: partials) == "[Liquid::SelfDrop]")
        #expect(try render("{% render 'p' with 'set' as self %}", partials: partials) == "[set]")
        #expect(try render("{% render 'p' with nil as other %}", partials: ["p": "[{{ other }}]"]) == "[]")
    }

    @Test func aCustomTagReadsVariablesByNameThroughSelf() throws {
        let source = "{% assign title = 'quiet' %}{% loud self[name] %}|{% loud self | map: 'title' | first %}"
        #expect(try ExtensionTesting.render(source, ["name": "title"]) == "QUIET|QUIET")
    }

    @Test func includeSharesTheCallersSelf() throws {
        let partials = ["shared": "{% assign from_partial = 'p' %}{{ self.article }}{{ self.argument }}"]
        let source = "{% include 'shared', argument: '!' %}{{ self.from_partial }}"
        #expect(try render(source, partials: partials) == "Hello!p")
        #expect(try render("{% include 'self' %}", partials: ["self": "{{ self.article }}"]) == "Hello")
    }

    @Test func aSelfFromAnotherRenderReadsNothing() throws {
        let stash = SelfStash()
        let keep = Filter(name: "keep") { input, _ in
            stash.value = input
            return input
        }
        let environment = Rendering.environment(filters: [keep])
        _ = try Rendering.render("{% assign x = 'first' %}{{ self | keep }}", [:], in: environment)
        let kept = try #require(stash.value)
        let source =
            "{% assign x = 'second' %}{% if old == self %}same{% endif %}{{ old.x }}|{{ old | map: 'x' | join }}|"
        #expect(try Rendering.render(source, ["old": kept], in: environment) == "||")
    }

    @Test func aRenderStartedByAnotherRendersFilterReadsOnlyItsOwnScopes() throws {
        let stash = SelfStash()
        let keep = Filter(name: "keep") { input, _ in
            stash.value = input
            return input
        }
        let environment = Rendering.environment(filters: [keep])
        let inner = try environment.parse(
            "[{{ o.secret }}|{{ o | map: 'secret' }}|{% assign z = self %}{{ o | map: 'secret' }}]", name: "inner")
        let drop = LiquidValue.drop(AnyLiquidDrop(RenderingDrop(template: inner, stash: stash)))
        let source = "{% assign secret = 'S' %}{% assign kept = self | keep %}{{ d | map: 'x' }}"
        #expect(try Rendering.render(source, ["d": drop], in: environment) == "[||]")
    }

    @Test func filtersReadSelfInsideNestedArraysAndWithoutAProperty() throws {
        let wrap = Filter(name: "wrap") { input, _ in .array([input]) }
        let environment = Rendering.environment(filters: [wrap])
        let nested = "{{ self | wrap | wrap | map: 'article' | join }}|{{ self | wrap | where: 'article' | size }}"
        #expect(try Rendering.render(nested, globals, in: environment) == "Hello|1")
        let plain = "{{ self | compact | size }}|{{ self | uniq | size }}|{{ self | sort | size }}|{{ self | sum }}"
        #expect(try render(plain) == "1|1|1|0")
        #expect(try render("{% assign s = self %}{{ products | map: 'title' | join }}") == "A B")
    }

    @Test func strictUndefinedVariablesFailOnlyForAKeyThatIsNoVariable() throws {
        #expect(try render("{{ self }}{{ self.nothing }}", undefined: .strict) == "Liquid::SelfDrop")
        let error = thrownLiquidError { try render("{{ self.missing }}", undefined: .strict) }
        #expect(error?.kind == .undefinedVariable)
        #expect(error?.message == "undefined variable self.missing")
    }
}
