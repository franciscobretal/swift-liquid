import Liquid
import Testing

/// Records every visit and leave, to check the order of a walk.
private struct Recorder: TemplateVisitor {
    var events: [String] = []
    var skipping: Set<String> = []

    mutating func visit(_ node: SyntaxNode) -> VisitAction {
        events.append("+" + label(node))
        return skipping.contains(node.name ?? "") ? .skipChildren : .visitChildren
    }

    mutating func leave(_ node: SyntaxNode) {
        events.append("-" + label(node))
    }

    private func label(_ node: SyntaxNode) -> String {
        switch node.kind {
        case .text: "text(\(node.text ?? ""))"
        case .output: "output"
        case .clause: "clause(\(node.name ?? ""))"
        default: node.name ?? "?"
        }
    }
}

/// A visitor that keeps only the nodes it is called for, using the defaults for the rest.
private struct Collector: TemplateVisitor {
    var nodes: [SyntaxNode] = []

    mutating func visit(_ node: SyntaxNode) -> VisitAction {
        nodes.append(node)
        return .visitChildren
    }
}

/// A visitor that implements nothing.
// It holds a value because Swift 6.0 to 6.4's thread sanitizer on Linux faults when a type of size zero is passed
// `inout` to a generic function off the main thread.
private struct Idle: TemplateVisitor {
    var unused = 0
}

@Suite("Template visitor")
struct TemplateVisitorTests {
    private func events(_ source: String, skipping: Set<String> = []) throws -> [String] {
        var recorder = Recorder(skipping: skipping)
        try AnalysisTesting.environment().parse(source).walk(&recorder)
        return recorder.events
    }

    private func nodes(_ source: String) throws -> [SyntaxNode] {
        var collector = Collector()
        try AnalysisTesting.environment().parse(source, name: "page").walk(&collector)
        return collector.nodes
    }

    @Test func nodesAreVisitedInSourceOrderAndLeftAfterTheirChildren() throws {
        #expect(
            try events("a{% if b %}c{% elsif d %}e{% else %}{{ f }}{% endif %}") == [
                "+text(a)", "-text(a)", "+if", "+text(c)", "-text(c)", "+clause(elsif)", "+text(e)", "-text(e)",
                "-clause(elsif)", "+clause(else)", "+output", "-output", "-clause(else)", "-if",
            ])
    }

    @Test func loopsCasesAndCustomBlocksHaveTheirClauses() throws {
        #expect(
            try events("{% for a in b %}x{% else %}y{% endfor %}") == [
                "+for", "+text(x)", "-text(x)", "+clause(else)", "+text(y)", "-text(y)", "-clause(else)", "-for",
            ])
        #expect(
            try events("{% case a %}{% when 1 %}x{% else %}y{% endcase %}") == [
                "+case", "+clause(when)", "+text(x)", "-text(x)", "-clause(when)", "+clause(else)", "+text(y)",
                "-text(y)", "-clause(else)", "-case",
            ])
        #expect(
            try events("{% repeat 1 %}x{% else %}y{% endrepeat %}{% loud a %}") == [
                "+repeat", "+text(x)", "-text(x)", "+clause(else)", "+text(y)", "-text(y)", "-clause(else)", "-repeat",
                "+loud", "-loud",
            ])
    }

    @Test func skippingChildrenStillLeavesTheNode() throws {
        #expect(
            try events("{% for a in b %}{{ a }}{% endfor %}{% capture c %}d{% endcapture %}", skipping: ["for"]) == [
                "+for", "-for", "+capture", "+text(d)", "-text(d)", "-capture",
            ])
    }

    @Test func nodesHaveTheirKindNameAndLocation() throws {
        let nodes = try nodes("hi\n{{ a | upcase }}{% assign b = c %}{% raw %}{{ x }}{% endraw %}")
        #expect(nodes.map(\.kind) == [.text, .output, .tag, .tag])
        #expect(nodes.map(\.name) == [nil, nil, "assign", "raw"])
        #expect(nodes.map(\.location.description) == ["page:1:1", "page:2:1", "page:2:17", "page:2:35"])
        #expect(nodes.map(\.text) == ["hi\n", nil, nil, "{{ x }}"])
        #expect(nodes.map(\.variableName) == [nil, nil, "b", nil])
    }

    @Test func nodesListTheExpressionsTheyEvaluate() throws {
        let nodes = try nodes(
            "{{ a | upcase }}{% for i in list limit: 2 offset: continue %}{% endfor %}{% render 'p' for x as y, z: 1 %}"
        )
        #expect(nodes[0].expressions.map(\.filters) == [["upcase"]])
        #expect(nodes[1].expressions.map(\.kind) == [.variable(VariableLookup([.key("list")]))])
        #expect(nodes[1].options.mapValues(\.kind) == ["limit": .literal(.int(2))])
        #expect(nodes[1].variableName == "i")
        #expect(nodes[2].expressions.map(\.kind) == [.variable(VariableLookup([.key("x")])), .literal(.int(1))])
        #expect(nodes[2].variableName == "y")
    }

    @Test func conditionsRangesAndLiteralsAreSummarised() throws {
        let nodes = try nodes(
            "{% if a > 1 %}{% elsif b %}{% endif %}{% tablerow c in (1..n) cols: 2 %}{% endtablerow %}{% cycle empty, blank %}{% case nil %}{% when x %}{% endcase %}"
        )
        #expect(nodes[0].expressions.map(\.kind) == [.condition])
        #expect(nodes[0].expressions.first?.variables == [VariableLookup([.key("a")])])
        #expect(nodes[1].kind == .clause)
        #expect(nodes[1].expressions.first?.variables == [VariableLookup([.key("b")])])
        let range = try #require(nodes[2].expressions.first)
        guard case .range(let lower, let upper) = range.kind else {
            Issue.record("expected a range: \(range.kind)")
            return
        }
        #expect(lower.kind == .literal(.int(1)))
        #expect(upper.kind == .variable(VariableLookup([.key("n")])))
        #expect(range.variables == [VariableLookup([.key("n")])])
        #expect(nodes[2].expressions.count == 1)
        #expect(nodes[2].options.mapValues(\.kind) == ["cols": .literal(.int(2))])
        #expect(nodes[2].variableName == "c")
        #expect(nodes[3].expressions.map(\.kind) == [.empty, .blank])
        #expect(nodes[4].expressions.map(\.kind) == [.literal(.null)])
        #expect(nodes[5].expressions.map(\.kind) == [.variable(VariableLookup([.key("x")]))])
    }

    @Test func customNodesAreHandedToTheVisitor() throws {
        let nodes = try nodes("{% loud a | upcase %}{{ b }}")
        #expect(nodes[0].customNode is LoudTag.Node)
        #expect(nodes[0].name == "loud")
        #expect(nodes[0].expressions.map(\.filters) == [["upcase"]])
        #expect(nodes[1].customNode == nil)
    }

    @Test func aVisitorWithNoMethodsWalksEverything() throws {
        var idle = Idle()
        try AnalysisTesting.environment().parse("{% if a %}{{ b }}{% endif %}").walk(&idle)
        idle.leave(try #require(nodes("x").first))
        #expect(idle.visit(try #require(nodes("x").first)) == .visitChildren)
    }

    @Test func locationsAreResolvedAcrossLines() throws {
        let nodes = try nodes("é\n\n  {% for a in b %}\n{{ a }}{% endfor %}")
        #expect(nodes.map { "\($0.location.line):\($0.location.column)" } == ["1:1", "3:3", "3:19", "4:1"])
    }

    @Test func pathsDescribeThemselvesAsWritten() {
        #expect(
            VariableLookup([.key("a"), .key("b-c"), .key("1"), .index(-1), .dynamic]).description
                == #"a.b-c["1"][-1][…]"#)
        #expect(VariableLookup([.dynamic, .key("x")]).root == nil)
        #expect(VariableLookup([.key("")]).description == #"[""]"#)
        #expect(VariableLookup([]).root == nil)
    }

    @Test func partialNodesShowTheirPartial() throws {
        let nodes = try nodes("{% render 'card' with product, size: 2 %}{% include name %}{{ x }}")
        #expect(nodes[0].partial?.name == "card")
        #expect(nodes[0].partial?.arguments.map(\.name) == ["size"])
        #expect(nodes[1].partial?.kind == .include)
        #expect(nodes[1].partial?.name == nil)
        #expect(nodes[2].partial == nil)
        #expect(nodes[2].options.isEmpty)
    }

    @Test func customClausesHoldTheExpressionsReadFromTheirMarkup() throws {
        let nodes = try nodes("{% only_if a > 1 %}x{% otherwise %}y{% endonly_if %}{% cycle group: 'a', 'b' %}")
        #expect(nodes[0].expressions.map(\.kind) == [.condition])
        let clause = try #require(nodes.first { $0.kind == .clause })
        #expect(clause.name == "otherwise")
        #expect(clause.expressions.isEmpty)
        let cycle = try #require(nodes.last)
        #expect(cycle.options.mapValues(\.kind) == ["group": .variable(VariableLookup([.key("group")]))])
        #expect(cycle.expressions.map(\.kind) == [.literal("a"), .literal("b")])
    }
}
