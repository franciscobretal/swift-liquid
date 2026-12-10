extension Analyzer {
    /// Reads what the caller evaluates for the partial, records the reference and, when partials are followed,
    /// goes through the partial before leaving the tag.
    mutating func enterPartial(_ partial: PartialNode, kind: PartialReference.Kind, at node: SyntaxNode) {
        read(node.element.expressions, at: node.location)
        if kind == .include, partial.binding == nil, case .literal(let name) = partial.name {
            // Without `with` or `for`, `include` passes the variable named like the partial.
            read(VariableLookup([.key(name)]), at: node.location)
        }
        partials.insert(PartialReference(partial, kind: kind, location: node.location))
        openPartials.append(follow(partial, kind: kind, at: node.location))
    }

    mutating func leavePartial() {
        switch openPartials.popLast() {
        case .render(let savedScopes, let savedCounters)?:
            (scopes, counters) = (savedScopes, savedCounters)
            activePartials.removeLast()
        case .include?:
            scopes.removeLast()
            activePartials.removeLast()
        case nil, .some(nil):
            break
        }
    }

    /// Starts going through the partial, in the scope it renders in, or records why it cannot.
    private mutating func follow(_ partial: PartialNode, kind: PartialReference.Kind, at location: TemplateLocation)
        -> FollowedPartial?
    {
        guard followsPartials else {
            return nil
        }
        guard case .literal(let name) = partial.name else {
            problems.insert(
                AnalysisProblem(kind: .dynamicPartialName, partialName: nil, location: location, error: nil))
            return nil
        }
        guard !activePartials.contains(name) else {
            // A partial that names itself, directly or not, adds nothing its first pass did not find.
            return nil
        }
        let names = partial.boundNames(kind: kind, name: name)
        let rendered = RenderedScope(name: name, names: names)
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

    /// The partial's number in the walker, once the limits allow following it and it is loaded.
    private mutating func admit(_ name: String, at location: TemplateLocation) -> Int? {
        let limits = environment.limits
        if activePartials.count >= limits.maxPartialDepth {
            report(.limitExceeded(.partialDepth), name, at: location)
            return nil
        }
        if score >= limits.maxRenderScore {
            report(.limitExceeded(.renderScore), name, at: location)
            return nil
        }
        switch loadedPartials[name] ?? load(name, at: location) {
        case .template(let template):
            return template
        case .failed(let kind, let error):
            report(kind, name, at: location, error: error)
            return nil
        }
    }

    private mutating func enter(_ template: Int, named name: String, kind: PartialReference.Kind, scope: Set<String>)
        -> FollowedPartial
    {
        let followed: FollowedPartial
        switch kind {
        case .render:
            followed = .render(scopes: scopes, counters: counters)
            (scopes, counters) = ([scope], [])
        case .include:
            followed = .include
            scopes.append(scope)
        }
        activePartials.append(name)
        walker.skipChildren()
        walker.push(walker.nodes(of: template), template: template)
        return followed
    }

    /// Asks the environment's ``PartialSource`` for the partial once, and parses it as a render would.
    private mutating func load(_ name: String, at location: TemplateLocation) -> LoadedPartial {
        let loaded = fetch(name, at: location)
        loadedPartials[name] = loaded
        return loaded
    }

    private mutating func fetch(_ name: String, at location: TemplateLocation) -> LoadedPartial {
        guard let source = environment.partials else {
            return .failed(.partialNotFound, nil)
        }
        charge(1)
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
            charge(1 + text.utf8.count / Renderer.sourceBytesPerPoint)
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
        _ kind: AnalysisProblem.Kind, _ name: String, at location: TemplateLocation, error: LiquidError? = nil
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
    /// `render … for`, `forloop`.
    fileprivate func boundNames(kind: PartialReference.Kind, name: String) -> Set<String> {
        var names = Set(arguments.map(\.name))
        let alias = self.alias ?? name.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init)
        guard kind == .include || binding != nil, let alias else {
            return names
        }
        names.insert(alias)
        if case .for? = binding, kind == .render {
            names.insert("forloop")
        }
        return names
    }
}
