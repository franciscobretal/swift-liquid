import Liquid
import Testing

/// What each standard tag reads, and which reads are global under Shopify's scoping.
@Suite("Variable analysis")
struct VariableAnalysisTests {
    private func globals(_ source: String) throws -> [String] {
        try AnalysisTesting.globals(source)
    }

    private func locals(_ source: String) throws -> [String] {
        try AnalysisTesting.locals(source)
    }

    @Test func outputsReadTheirValueAndFilterArguments() throws {
        #expect(
            try globals("{{ product.title | append: suffix, sep: separator }}") == [
                "product.title", "suffix", "separator",
            ])
        #expect(try globals("{{ 'text' | upcase }}{{ 1 }}{{ (1..3) }}") == [])
        #expect(try globals("{% echo article.author.name %}") == ["article.author.name"])
    }

    @Test func pathsAreWrittenWithBracketsIndexesAndComputedKeys() throws {
        #expect(try globals("{{ a.b['c'][0]['d e'].size }}") == [#"a.b.c[0]["d e"].size"#])
        #expect(try globals("{{ pages[page.handle].title }}") == ["pages[…].title", "page.handle"])
        #expect(try globals("{{ [key] }}") == ["[…]", "key"])
        #expect(try globals("{{ settings['1st'] }}") == [#"settings["1st"]"#])
    }

    @Test func rangesAndConditionsReadEveryOperand() throws {
        #expect(try globals("{% for i in (start..finish) %}{% endfor %}") == ["start", "finish"])
        #expect(
            try globals("{% if a > b and c contains d or e %}{% elsif f %}{% else %}{% endif %}") == [
                "a", "b", "c", "d", "e", "f",
            ])
        #expect(try globals("{% unless user.admin %}{% endunless %}") == ["user.admin"])
        #expect(try globals("{% if x == empty or y != blank %}{% endif %}") == ["x", "y"])
    }

    @Test func assignAndCaptureMakeLaterReadsLocal() throws {
        let source =
            "{{ title }}{% assign title = product.title %}{{ title }}{% capture body %}{{ body }}{% endcapture %}{{ body }}"
        #expect(try globals(source) == ["title", "product.title", "body"])
        #expect(try locals(source) == ["title", "body"])
    }

    @Test func anAssignReadsItsValueBeforeItSetsTheName() throws {
        #expect(try globals("{% assign count = count | plus: 1 %}{{ count }}") == ["count"])
        #expect(try locals("{% assign count = count | plus: 1 %}{{ count }}") == ["count"])
    }

    @Test func anAssignmentThatMayNotRunLeavesLaterReadsGlobal() throws {
        let sources = [
            "{% if false %}{% assign secret = 1 %}{% endif %}{{ secret }}",
            "{% if a %}{% assign secret = 1 %}{% elsif b %}{% assign secret = 2 %}{% endif %}{{ secret }}",
            "{% if a %}{% assign secret = 1 %}{% else %}{% assign other = 2 %}{% endif %}{{ secret }}",
            "{% unless a %}{% capture secret %}x{% endcapture %}{% endunless %}{{ secret }}",
            "{% case a %}{% when 1 %}{% assign secret = 1 %}{% endcase %}{{ secret }}",
            "{% case a %}{% when 1 %}{% assign secret = 1 %}{% when 2 %}{% else %}{% assign secret = 3 %}{% endcase %}{{ secret }}",
            "{% for i in (1..0) %}{% assign secret = 1 %}{% endfor %}{{ secret }}",
            "{% for i in a %}{% else %}{% assign secret = 1 %}{% endfor %}{{ secret }}",
            "{% tablerow i in a %}{% assign secret = 1 %}{% endtablerow %}{{ secret }}",
            "{% ifchanged %}{% assign secret = 1 %}{% endifchanged %}{{ secret }}",
            "{% if a %}{% break %}{% assign secret = 1 %}{% else %}{% assign secret = 1 %}{% endif %}{{ secret }}",
            "{% if a %}{% increment secret %}{% endif %}{{ secret }}",
            "{% repeat a %}{% assign secret = 1 %}{% endrepeat %}{{ secret }}",
        ]
        for source in sources {
            #expect(try globals(source).last == "secret", "\(source)")
        }
    }

    @Test func anAssignmentEveryBranchMakesIsCertain() throws {
        let sources = [
            "{% if a %}{% assign x = 1 %}{% else %}{% assign x = 2 %}{% endif %}{{ x }}",
            "{% if a %}{% assign x = 1 %}{% elsif b %}{% capture x %}{% endcapture %}{% else %}{% assign x = 3 %}{% endif %}{{ x }}",
            "{% unless a %}{% assign x = 1 %}{% else %}{% assign x = 2 %}{% endunless %}{{ x }}",
            "{% case a %}{% when 1 %}{% assign x = 1 %}{% else %}{% assign x = 2 %}{% endcase %}{{ x }}",
            "{% if a %}{% if b %}{% assign x = 1 %}{% else %}{% assign x = 2 %}{% endif %}{% else %}{% assign x = 3 %}{% endif %}{{ x }}",
            "{% liquid\nassign x = 1\n%}{{ x }}",
            "{% capture c %}{% assign x = 1 %}{% endcapture %}{{ x }}",
            "{% if a %}{% assign x = 1 %}{% endif %}{% assign x = 2 %}{{ x }}",
        ]
        for source in sources {
            #expect(try locals(source).last == "x", "\(source)")
        }
    }

    @Test func insideABranchItsOwnAssignmentsAreCertain() throws {
        let source =
            "{% if a %}{% assign x = 1 %}{{ x }}{% else %}{{ x }}{% endif %}{% for i in l %}{% assign y = 1 %}{{ y }}{% endfor %}"
        #expect(try locals(source) == ["x", "y"])
        #expect(try globals(source) == ["a", "x", "l"])
    }

    @Test func assignmentsBeforeABlockStayCertainInsideAndAfterIt() throws {
        let source = "{% assign x = 1 %}{% for i in l %}{{ x }}{% endfor %}{% if a %}{% else %}{% endif %}{{ x }}"
        #expect(try globals(source) == ["l", "a"])
        #expect(try locals(source) == ["x", "x"])
    }

    @Test func loopVariablesAndLoopObjectsAreLocalOnlyInTheirBody() throws {
        let source = """
            {% for item in collection.products limit: max offset: skip %}{{ item.title }}{{ forloop.index }}\
            {% else %}{{ item }}{% endfor %}{{ item }}{{ forloop }}
            """
        #expect(try globals(source) == ["collection.products", "max", "skip", "item", "item", "forloop"])
        #expect(try locals(source) == ["item.title", "forloop.index"])
        let table =
            "{% tablerow cell in cells cols: width %}{{ cell }}{{ tablerowloop.col }}{% endtablerow %}{{ cell }}"
        #expect(try globals(table) == ["cells", "width", "cell"])
        #expect(try locals(table) == ["cell", "tablerowloop.col"])
    }

    @Test func nestedLoopsSeeTheirOuterLoopVariables() throws {
        let source =
            "{% for a in as %}{% for b in a.bs %}{{ a }}{{ b }}{{ forloop.parentloop }}{% endfor %}{% endfor %}"
        #expect(try globals(source) == ["as"])
        #expect(try locals(source) == ["a.bs", "a", "b", "forloop.parentloop"])
    }

    @Test func caseReadsItsSubjectAndWhenValues() throws {
        let source = "{% case product.type %}{% when 'hat', other %}{{ x }}{% else %}{{ y }}{% endcase %}"
        #expect(try globals(source) == ["product.type", "other", "x", "y"])
    }

    @Test func cycleReadsItsGroupAndValues() throws {
        #expect(try globals("{% cycle group: 'a', b %}") == ["group", "b"])
        #expect(try globals("{% cycle 'a', 'b' %}") == [])
    }

    @Test func countersReadTheirGlobalOnceAndAreLocalAfterwards() throws {
        let source = "{% increment visits %}{% increment visits %}{{ visits }}{% decrement other %}{{ other }}"
        #expect(try globals(source) == ["visits", "other"])
        #expect(try locals(source) == ["visits", "other"])
    }

    @Test func blocksWithoutScopesAreTransparent() throws {
        let source =
            "{% ifchanged %}{{ a }}{% endifchanged %}{% liquid\nassign b = c\necho b\n%}{% raw %}{{ d }}{% endraw %}"
        #expect(try globals(source) == ["a", "c"])
        #expect(try locals(source) == ["b"])
    }

    @Test func aReadRepeatedInOneTagIsListedOnce() throws {
        #expect(try globals("{% if a and a %}{% endif %}{{ a }}") == ["a", "a"])
        let analysis = try AnalysisTesting.analyze("{% if a and a %}{% endif %}{{ a }}")
        #expect(analysis.variables.map(\.location.column) == [1, 28])
    }

    @Test func readsAreLocatedAtTheirTagOrClause() throws {
        let analysis = try AnalysisTesting.analyze(
            "{% if a %}\n{% elsif b %}{% endif %}\n{% case c %}{% when d %}{% endcase %}")
        #expect(
            analysis.variables.map { "\($0.location.line):\($0.location.column)" } == ["1:1", "2:1", "3:1", "3:13"])
        #expect(analysis.variables.allSatisfy { $0.location.templateName == "test" })
    }

    @Test func filtersAreListedWhereTheyAreWritten() throws {
        let analysis = try AnalysisTesting.analyze(
            "{{ a | upcase | append: b }}{% assign c = d | split: ',' %}{% for i in (1..2) %}{{ i | plus: 1 }}{% endfor %}"
        )
        #expect(analysis.filters.map(\.name) == ["upcase", "append", "split", "plus"])
        #expect(analysis.filters.map(\.location.offset) == [7, 16, 46, 87])
    }

    @Test func undefinedFiltersInLaxModeAreListedByName() throws {
        let analysis = try AnalysisTesting.analyze("{{ a | no_such_filter }}", .lax)
        #expect(analysis.filters.map(\.name) == ["no_such_filter"])
    }

    @Test func tagsAreListedButNotClausesOrOutputs() throws {
        let source =
            "{% if a %}{% elsif b %}{% else %}{{ c }}{% endif %}{% for i in x %}{% break %}{% continue %}{% endfor %}{% comment %}x{% endcomment %}"
        let analysis = try AnalysisTesting.analyze(source)
        #expect(analysis.tags.map(\.name) == ["if", "for", "break", "continue"])
        #expect(analysis.tags.map(\.location.offset) == [0, 51, 67, 78])
    }

    @Test func everyStandardTagIsNamed() throws {
        let source = """
            {% assign a = 1 %}{% capture b %}{% endcapture %}{% unless c %}{% endunless %}{% case d %}{% endcase %}\
            {% tablerow e in f %}{% endtablerow %}{% cycle 'g' %}{% increment h %}{% decrement h %}{% echo i %}\
            {% raw %}{% endraw %}{% liquid echo j %}{% ifchanged %}{% endifchanged %}{% render 'k' %}{% include 'l' %}
            """
        #expect(
            try AnalysisTesting.analyze(source).tags.map(\.name) == [
                "assign", "capture", "unless", "case", "tablerow", "cycle", "increment", "decrement", "echo", "raw",
                "liquid", "echo", "ifchanged", "render", "include",
            ])
    }

    @Test func anEmptyTemplateHasAnEmptyAnalysis() throws {
        let analysis = try AnalysisTesting.analyze("")
        #expect(analysis.variables.isEmpty && analysis.filters.isEmpty && analysis.tags.isEmpty)
        #expect(analysis.partials.isEmpty && analysis.problems.isEmpty)
    }

    @Test func analysingTwiceGivesTheSameResult() throws {
        let template = try AnalysisTesting.environment().parse("{% for a in b %}{{ a | upcase }}{% endfor %}")
        #expect(template.analyze() == template.analyze())
    }
}
