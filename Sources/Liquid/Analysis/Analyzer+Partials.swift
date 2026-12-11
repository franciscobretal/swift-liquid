extension Analyzer {
    /// Reads what the caller evaluates for the partial, in the order rendering evaluates it, records the reference
    /// and, when partials are followed, goes through the partial before leaving the tag.
    mutating func enterPartial(_ partial: PartialNode, kind: PartialReference.Kind, at node: SyntaxNode) {
        let reference = PartialReference(partial, kind: kind, location: node.location)
        budget.charge(1 + reference.arguments.count)
        partials.insert(reference)
        readHead(of: partial, kind: kind, at: node.location)
        switch kind {
        case .render:
            read(partial.arguments.map { .expression($0.value) }, at: node.location)
            openPartials.append(follow(partial, kind: kind, at: node.location))
        case .include:
            // The arguments are set one by one in a new scope, so each may read the ones before it.
            scopes.push([])
            readArguments(of: partial, at: node.location)
            let followed = follow(partial, kind: kind, at: node.location)
            if case .none = followed {
                scopes.pop()
            }
            openPartials.append(followed)
        }
    }

    /// The computed name, then the bound value or, for `include` without one, the variable named like the partial.
    private mutating func readHead(of partial: PartialNode, kind: PartialReference.Kind, at location: TemplateLocation)
    {
        if case .dynamic(let name) = partial.name {
            read([.expression(name)], at: location)
        }
        switch partial.binding {
        case .with(let value)?, .for(let value)?:
            read([.expression(value)], at: location)
        case nil:
            guard kind == .include, case .literal(let name) = partial.name else {
                return
            }
            read(VariableLookup([.key(name)]), at: location)
        }
    }

    private mutating func readArguments(of partial: PartialNode, at location: TemplateLocation) {
        for argument in partial.arguments {
            read([.expression(argument.value)], at: location)
            scopes.add(argument.name)
        }
    }

    /// Records the partial a custom node renders and, when partials are followed, goes through it as through a
    /// `render` partial, one level of nesting deeper, as the renderer counts it.
    mutating func enterCustomPartial(_ partial: CustomPartial, in template: Int) {
        let location = walker.location(at: partial.offset, template: template)
        budget.charge(1 + partial.arguments.count)
        partials.insert(
            PartialReference(
                kind: .render, name: partial.name, binding: nil, alias: nil, arguments: partial.arguments,
                location: location))
        nesting += 1
        guard followsPartials else {
            return openPartials.append(nil)
        }
        guard let name = partial.name else {
            report(.dynamicPartialName, nil, at: location)
            return openPartials.append(nil)
        }
        openPartials.append(follow(named: name, kind: .render, names: partial.names, at: location))
    }

    mutating func leaveCustomPartial() {
        leavePartial()
        nesting -= 1
    }

    mutating func leavePartial() {
        switch openPartials.popLast() {
        case .render(let savedState, let savedScopes)?:
            (state, scopes) = (savedState, savedScopes)
            closePartial()
        case .include?:
            scopes.pop()
            closePartial()
        case nil, .some(.none):
            break
        }
    }

    private mutating func closePartial() {
        activePartials.removeLast()
        nesting -= Self.partialNesting
    }

    /// The levels of nesting a partial takes, as the renderer counts them: the partial, and its body.
    private static let partialNesting = Renderer.partialNesting + 1

    /// Starts going through the partial, in the scope it renders in, or records why it cannot.
    private mutating func follow(_ partial: PartialNode, kind: PartialReference.Kind, at location: TemplateLocation)
        -> FollowedPartial?
    {
        guard followsPartials else {
            return nil
        }
        guard case .literal(let name) = partial.name else {
            report(.dynamicPartialName, nil, at: location)
            return nil
        }
        return follow(named: name, kind: kind, names: partial.boundNames(kind: kind, name: name), at: location)
    }

    /// Starts going through the partial `name`, whose scope starts with `names`, or records why it cannot.
    private mutating func follow(
        named name: String, kind: PartialReference.Kind, names: Set<String>, at location: TemplateLocation
    ) -> FollowedPartial? {
        guard kind == .render || includeIsAllowed else {
            report(.includeNotAllowed, name, at: location)
            return nil
        }
        guard !activePartials.contains(where: { $0.name == name }) else {
            // A partial that names itself, directly or not, adds nothing its first pass did not find.
            return nil
        }
        let rendered = RenderedScope(name: ByteKey(text: name), names: names)
        guard kind == .include || !renderedScopes.contains(rendered) else {
            return nil
        }
        guard let template = admit(name, at: location) else {
            return nil
        }
        if kind == .render {
            renderedScopes.insert(rendered)
        }
        return enter(template, named: name, kind: kind, scope: names)
    }

    /// Whether rendering would run an `include` here: the environment allows it, and no `render` partial is open.
    private var includeIsAllowed: Bool {
        environment.allowsInclude && !activePartials.contains { $0.isRender }
    }

    /// The partial's number in the walker, once the limits allow following it and it is loaded, its source charged
    /// to the score.
    private mutating func admit(_ name: String, at location: TemplateLocation) -> Int? {
        if let limit = limitReached() {
            report(.limitExceeded(limit), name, at: location)
            return nil
        }
        switch loadedPartials[ByteKey(text: name)] ?? load(name, at: location) {
        case .template(let template):
            let cost = 1 + walker.sourceBytes(of: template) / Renderer.sourceBytesPerPoint
            guard budget.allows(cost) else {
                report(.limitExceeded(.renderScore), name, at: location)
                return nil
            }
            budget.charge(cost)
            return template
        case .failed(let kind, let error):
            report(kind, name, at: location, error: error)
            return nil
        }
    }

    /// The limit following one more partial would pass, if any.
    private mutating func limitReached() -> LimitKind? {
        budget.checkClock()
        let tooDeep = nesting + Self.partialNesting > Renderer.maxNesting
        if activePartials.count >= environment.limits.maxPartialDepth || tooDeep {
            return .partialDepth
        }
        if budget.isOutOfTime {
            return .deadline
        }
        return budget.allows(1) ? nil : .renderScore
    }

    private mutating func enter(_ template: Int, named name: String, kind: PartialReference.Kind, scope: Set<String>)
        -> FollowedPartial
    {
        let followed: FollowedPartial
        var items = walker.nodes(of: template)
        switch kind {
        case .render:
            followed = .render(state: state, scopes: scopes)
            (state, scopes) = (AssignmentState(assigned: scope), ScopeNames())
        case .include:
            followed = .include
            for name in scope {
                scopes.add(name)
            }
            // An `include` of an empty array renders nothing, so what it assigns is only possibly assigned.
            items = WalkItem.possibly(items)
        }
        activePartials.append((name, kind == .render))
        nesting += Self.partialNesting
        walker.push(items, template: template)
        return followed
    }

    /// Asks the environment's ``PartialSource`` for the partial once, and parses it as a render would.
    private mutating func load(_ name: String, at location: TemplateLocation) -> LoadedPartial {
        let loaded = fetch(name, at: location)
        loadedPartials[ByteKey(text: name)] = loaded
        return loaded
    }

    private mutating func fetch(_ name: String, at location: TemplateLocation) -> LoadedPartial {
        guard let source = environment.partials else {
            return .failed(.partialNotFound, nil)
        }
        budget.charge(1)
        let content: PartialContent?
        do {
            content = try source.partial(named: name)
        } catch {
            return .failed(.partialFailed, Self.liquidError(error, at: location))
        }
        switch content {
        case .template(let template):
            return .template(walker.add(template))
        case .source(let text):
            // Parsing builds a template many times the size of its source, so a partial is parsed only within the
            // score, as rendering parses it.
            let cost = 1 + text.utf8.count / Renderer.sourceBytesPerPoint
            guard budget.allows(cost) else {
                return .failed(.limitExceeded(.renderScore), nil)
            }
            budget.charge(cost)
            return parse(text, name: name, at: location)
        case nil:
            return .failed(.partialNotFound, nil)
        }
    }

    private mutating func parse(_ text: String, name: String, at location: TemplateLocation) -> LoadedPartial {
        do {
            return .template(walker.add(try environment.parse(text, name: name)))
        } catch {
            return .failed(.partialFailed, Self.liquidError(error, at: location))
        }
    }

    private mutating func report(
        _ kind: AnalysisProblem.Kind, _ name: String?, at location: TemplateLocation, error: LiquidError? = nil
    ) {
        problems.insert(AnalysisProblem(kind: kind, partialName: name, location: location, error: error))
    }

    /// `error` as a ``LiquidError``, located at the tag when it has no location of its own.
    private static func liquidError(_ error: any Error, at location: TemplateLocation) -> LiquidError {
        guard let error = error as? LiquidError else {
            return LiquidError(kind: .render, message: String(describing: error), location: location)
        }
        return LiquidError(kind: error.kind, message: error.message, location: error.location ?? location)
    }
}

extension PartialNode {
    /// The names the partial's scope starts with: its arguments, the name its value is bound to and, for
    /// `render … for`, `forloop`, which rendering sets to nil when the value is not a collection.
    fileprivate func boundNames(kind: PartialReference.Kind, name: String) -> Set<String> {
        var names = Set(arguments.map(\.name))
        guard kind == .include || binding != nil else {
            return names
        }
        names.insert(alias ?? Renderer.lastComponent(of: name))
        if case .for? = binding, kind == .render {
            names.insert("forloop")
        }
        return names
    }
}
