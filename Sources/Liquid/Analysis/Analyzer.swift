/// Builds a ``TemplateAnalysis`` from a walk of a template and, when asked, of the partials it names.
///
/// Scopes follow the renderer's: `assign` and `capture` write to the outermost scope, loops push a scope for their
/// variable and loop object, `render` starts an isolated scope with its arguments and `include` pushes one onto the
/// caller's. Each event of the walk scores a point, and partials are followed only while the score is below
/// ``LiquidLimits/maxRenderScore`` and their nesting below ``LiquidLimits/maxPartialDepth``.
struct Analyzer {
    let environment: Environment
    let followsPartials: Bool
    var walker: SyntaxWalker
    var scopes: [Set<String>] = [[]]
    var counters: Set<String> = []
    var score = 0
    /// The partials being followed, outermost first.
    var activePartials: [String] = []
    /// For each `render` and `include` entered and not yet left, the partial followed there, if any.
    var openPartials: [FollowedPartial?] = []
    var loadedPartials: [String: LoadedPartial] = [:]
    var renderedScopes: Set<RenderedScope> = []
    var variables = UniqueList<VariableReference>()
    var filters = UniqueList<FilterReference>()
    var tags = UniqueList<TagReference>()
    var partials = UniqueList<PartialReference>()
    var problems = UniqueList<AnalysisProblem>()

    /// The bytes of text that score a point, as when rendering.
    private static let textBytesPerPoint = 32

    init(_ template: Template, followingPartials: Bool) {
        environment = template.environment
        followsPartials = followingPartials
        walker = SyntaxWalker(template)
    }

    mutating func run() -> TemplateAnalysis {
        while let event = walker.next() {
            charge(1)
            switch event {
            case .enter(let node): enter(node)
            case .leave(let node): leave(node)
            case .action(let action, let template): perform(action, in: template)
            }
        }
        return TemplateAnalysis(
            variables: variables.elements, filters: filters.elements, tags: tags.elements,
            partials: partials.elements, problems: problems.elements)
    }

    mutating func charge(_ points: Int) {
        let (sum, overflow) = score.addingReportingOverflow(points)
        score = overflow ? Int.max : sum
    }

    private mutating func enter(_ node: SyntaxNode) {
        let template = walker.currentTemplate
        recordFilters(of: node.element.expressions, in: template)
        guard case .node(let syntax) = node.element else {
            return read(node.element.expressions, at: node.location)
        }
        if let name = syntax.tagName {
            tags.insert(TagReference(name: name, location: node.location))
        }
        switch syntax {
        case .text(let text, _):
            charge(text.utf8.count / Self.textBytesPerPoint)
        case .custom(let custom):
            enterCustom(custom, in: template)
        case .render(let partial):
            enterPartial(partial, kind: .render, at: node)
        case .include(let partial):
            enterPartial(partial, kind: .include, at: node)
        default:
            read(node.element.expressions, at: node.location)
        }
    }

    private mutating func leave(_ node: SyntaxNode) {
        switch node.element {
        case .node(.render), .node(.include): leavePartial()
        default: break
        }
    }

    /// Asks the host's node what it does, and goes through that instead of the node's bodies.
    private mutating func enterCustom(_ custom: CustomNode, in template: Int) {
        var analysis = NodeAnalysis(custom)
        custom.node.analyze(into: &analysis)
        walker.skipChildren()
        walker.push(analysis.finish(), template: template)
    }

    private mutating func perform(_ action: AnalysisAction, in template: Int) {
        switch action {
        case .read(let expression, let offset):
            read([expression], at: walker.location(at: offset, template: template))
        case .assign(let name):
            scopes[0].insert(name)
        case .count(let name, let offset):
            countCounter(name, at: walker.location(at: offset, template: template))
        case .pushScope(let names):
            scopes.append(Set(names))
        case .popScope where scopes.count > 1:
            scopes.removeLast()
        case .popScope:
            break
        }
    }

    /// A counter starts from the global of its name, as in Shopify, so the first `increment` or `decrement` of it
    /// reads that global; later reads of the name find the counter.
    private mutating func countCounter(_ name: String, at location: TemplateLocation) {
        guard counters.insert(name).inserted else {
            return
        }
        variables.insert(VariableReference(lookup: VariableLookup([.key(name)]), isGlobal: true, location: location))
    }

    mutating func read(_ expressions: [ExpressionSource], at location: TemplateLocation) {
        for expression in expressions {
            for lookup in expression.lookups {
                read(lookup, at: location)
            }
        }
    }

    mutating func read(_ lookup: VariableLookup, at location: TemplateLocation) {
        variables.insert(VariableReference(lookup: lookup, isGlobal: isGlobal(lookup), location: location))
    }

    private func isGlobal(_ lookup: VariableLookup) -> Bool {
        guard let root = lookup.root else {
            return true
        }
        return !counters.contains(root) && !scopes.contains { $0.contains(root) }
    }

    private mutating func recordFilters(of expressions: [ExpressionSource], in template: Int) {
        for expression in expressions {
            for call in expression.filterCalls {
                let location = walker.location(at: call.sourceOffset, template: template)
                filters.insert(FilterReference(name: call.filter.name, location: location))
            }
        }
    }
}
