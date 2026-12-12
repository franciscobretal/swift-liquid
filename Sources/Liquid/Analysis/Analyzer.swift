/// Builds a ``TemplateAnalysis`` from a walk of a template and, when asked, of the partials it names.
///
/// Scopes follow the renderer's: `assign` and `capture` write to the outermost scope, loops push a scope for their
/// variable and loop object, `render` starts an isolated scope with its arguments and `include` pushes one onto the
/// caller's. A variable counts as set only where the template certainly set it: what a branch, a loop body, an
/// `include` or a custom block's body assigns is only possibly assigned after it, unless every branch of an `if`,
/// `unless` or `case` with an `else` assigns it. A read of anything else is global.
///
/// The work is scored as rendering scores it, and partials are followed only within ``LiquidLimits/maxRenderScore``,
/// ``LiquidLimits/maxRenderDuration``, ``LiquidLimits/maxPartialDepth`` and the renderer's nesting bound.
struct Analyzer {
    let environment: Environment
    let followsPartials: Bool
    var walker: SyntaxWalker
    var state = AssignmentState()
    var choices: [ChoiceFrame] = []
    var scopes = ScopeNames()
    /// The levels of nesting open, counted as the renderer counts them.
    var nesting = 1
    var budget: AnalysisBudget
    /// The partials being followed, outermost first, and whether each is a `render`.
    var activePartials: [(name: String, isRender: Bool)] = []
    /// For each `render` and `include` entered and not yet left, the partial followed there, if any.
    var openPartials: [FollowedPartial?] = []
    var loadedPartials: [ByteKey: LoadedPartial] = [:]
    var renderedScopes: Set<RenderedScope> = []
    var variables = UniqueList<VariableReference>()
    var filters = UniqueList<FilterReference>()
    var tags = UniqueList<TagReference>()
    var partials = UniqueList<PartialReference>(capacity: Self.maxPartials)
    var problems = UniqueList<AnalysisProblem>(capacity: Self.maxProblems)

    /// The most partial references an analysis lists.
    static let maxPartials = 10_000
    /// The most problems an analysis lists.
    static let maxProblems = 100

    init(_ template: Template, followingPartials: Bool) {
        environment = template.environment
        followsPartials = followingPartials
        walker = SyntaxWalker(template)
        budget = AnalysisBudget(environment.limits)
    }

    mutating func run() -> TemplateAnalysis {
        while let event = walker.next(), !stopsAtTheDeadline(before: event) {
            budget.charge(1)
            switch event {
            case .enter(let node): enter(node)
            case .leave(let node): leave(node)
            case .action(let action, let template): perform(action, in: template)
            }
        }
        return TemplateAnalysis(
            variables: variables.elements, filters: filters.elements, tags: tags.elements,
            partials: partials.elements, problems: problems.elements, omittedPartialCount: partials.omitted,
            omittedProblemCount: problems.omitted)
    }

    /// Whether the walk ends before `event` because analysis has run past ``LiquidLimits/maxRenderDuration``,
    /// recording where. Only a node entered is a place to stop: what follows one, its actions and its leaving, is
    /// bounded by the node itself.
    private mutating func stopsAtTheDeadline(before event: WalkEvent) -> Bool {
        guard budget.isOutOfTime, case .enter(let node) = event else {
            return false
        }
        let place = walker.place(of: node.location, template: walker.currentTemplate)
        problems.insert(
            AnalysisProblem(kind: .stopped(.deadline), partialName: nil, location: node.location, error: nil),
            in: place.name, ignoringCapacity: true)
        return true
    }

    private mutating func enter(_ node: SyntaxNode) {
        let template = walker.currentTemplate
        let place = walker.place(of: node.location, template: template)
        nesting += node.element.nestingLevels
        guard case .node(let syntax) = node.element else {
            recordFilters(of: node.element.expressions, in: template)
            return read(node.element.expressions, at: place)
        }
        if let name = syntax.tagName {
            tags.insert(TagReference(name: name, location: node.location), in: place.name)
        }
        switch syntax {
        case .text(let text, _):
            budget.charge(LiquidValue.textCost(text.utf8.count))
        case .break, .continue:
            state.isReachable = false
        case .custom(let custom):
            recordFilters(of: custom.expressions.map(ExpressionSource.init), in: template)
            enterCustom(custom, in: template)
        case .render(let partial):
            enterPartial(partial, kind: .render, at: place)
        case .include(let partial):
            enterPartial(partial, kind: .include, at: place)
        default:
            recordFilters(of: node.element.expressions, in: template)
            read(node.element.expressions, at: place)
        }
    }

    private mutating func leave(_ node: SyntaxNode) {
        nesting -= node.element.nestingLevels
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
            read([expression], at: walker.place(at: offset, template: template))
        case .assign(let name) where state.isReachable:
            state.assigned.insert(name)
        case .assign:
            break
        case .count(let name, let offset):
            countCounter(name, at: walker.place(at: offset, template: template))
        case .pushScope(let names):
            scopes.push(names)
        case .popScope:
            scopes.pop()
        case .beginChoice, .endBranch, .endChoice:
            choose(action)
        case .renderPartial(let partial):
            enterCustomPartial(partial, in: template)
        case .leavePartial:
            leavePartial()
        }
    }

    /// Opens, divides and closes code that may run or not, so that only what is certainly assigned stays assigned.
    private mutating func choose(_ action: AnalysisAction) {
        switch action {
        case .beginChoice:
            choices.append(ChoiceFrame(before: state))
        case .endBranch:
            guard let last = choices.indices.last else {
                return
            }
            choices[last].common = choices[last].common.map { $0.meeting(state) } ?? state
            state = choices[last].before
        case .endChoice(let exhaustive):
            guard let choice = choices.popLast() else {
                return
            }
            state = exhaustive ? choice.common ?? choice.before : choice.before
            state.isReachable = choice.before.isReachable
        default:
            break
        }
    }

    /// A counter starts from the global of its name, as in Shopify, so an `increment` or `decrement` of a name not
    /// certainly counted yet reads that global; reads of the name after it are local.
    private mutating func countCounter(_ name: String, at place: Place) {
        if !state.counters.contains(name) {
            variables.insert(
                VariableReference(lookup: VariableLookup([.key(name)]), isGlobal: true, location: place.location),
                in: place.name)
        }
        if state.isReachable {
            state.counters.insert(name)
        }
    }

    mutating func read(_ expressions: [ExpressionSource], at place: Place) {
        for expression in expressions {
            let lookups = expression.lookups
            budget.charge(1 + lookups.count)
            for lookup in lookups {
                read(lookup, at: place)
            }
        }
    }

    mutating func read(_ lookup: VariableLookup, at place: Place) {
        let lookup = readingThroughSelf(lookup)
        variables.insert(
            VariableReference(lookup: lookup, isGlobal: isGlobal(lookup), location: place.location), in: place.name)
    }

    private func isGlobal(_ lookup: VariableLookup) -> Bool {
        guard let root = lookup.root else {
            return true
        }
        return !isSet(root)
    }

    /// Whether the template has certainly set `name` here: in a scope it is in, by `assign` or `capture`, or as a
    /// counter.
    private func isSet(_ name: String) -> Bool {
        scopes.contains(name) || state.assigned.contains(name) || state.counters.contains(name)
    }

    /// A read through the scope's `self` object as the read of the variable it reaches, as rendering reads it:
    /// `self.title` and `self["title"]` read `title`, `self[key]` a variable whose name is computed, and
    /// `self.self.title` the variable `self`, which only a global may hold here. `self` read whole or by an index
    /// stays as it is written, and so does every read once the template has set `self` itself, which then hides the
    /// object. Analysis cannot tell whether a global named `self` hides it.
    private func readingThroughSelf(_ lookup: VariableLookup) -> VariableLookup {
        let components = lookup.components
        guard lookup.root == "self", components.count > 1, Self.namesVariable(components[1]), !isSet("self") else {
            return lookup
        }
        return VariableLookup(Array(components.dropFirst()))
    }

    /// Whether a step read from `self` names a variable: a key does, and a computed key may; an index does not.
    private static func namesVariable(_ component: PathComponent) -> Bool {
        guard case .index = component else {
            return true
        }
        return false
    }

    private mutating func recordFilters(of expressions: [ExpressionSource], in template: Int) {
        for expression in expressions {
            for call in expression.filterCalls {
                budget.charge(1 + call.positional.count + call.keyword.count)
                let place = walker.place(at: call.sourceOffset, template: template)
                filters.insert(FilterReference(name: call.filter.name, location: place.location), in: place.name)
            }
        }
    }
}
