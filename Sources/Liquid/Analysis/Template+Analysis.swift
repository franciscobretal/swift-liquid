extension Template {
    /// What the template reads and uses, found without rendering it: the variables it reads, global or local, the
    /// filters and tags it uses, and the partials it names with their arguments.
    ///
    /// ```swift
    /// let partials = InMemoryPartials(sources: ["byline": "By {{ author.name }} on {{ site.name }}"])
    /// let environment = Environment(partials: partials)
    /// let page = try environment.parse("{% render 'byline', author: article.author %}", name: "article")
    /// let analysis = page.analyze(followingPartials: true)
    /// let globals = analysis.globals.map { "\($0.location.templateName): \($0.lookup)" }
    /// // globals == ["article: article.author", "byline: site.name"]
    /// ```
    ///
    /// Analysis never throws and never renders. A partial it cannot follow, because the source has no such
    /// partial or fails, its source does not parse, `include` computes its name, or a limit stops it, is listed in
    /// ``TemplateAnalysis/problems``, and the rest of the analysis goes on. So is an `include` that rendering would
    /// refuse. Following stays within the environment's limits: partials nest at most
    /// ``LiquidLimits/maxPartialDepth`` deep and no deeper than rendering allows with their blocks, work is scored
    /// against ``LiquidLimits/maxRenderScore`` as rendering scores it, and analysis stops, with a problem saying
    /// where (``AnalysisProblem/Kind/stopped(_:)``), once it has run for ``LiquidLimits/maxRenderDuration``. A
    /// partial that names itself, directly or through others, is not entered again while it is being analysed.
    ///
    /// - Parameter followingPartials: Whether to load the partials that `render` and `include` name from the
    ///   environment's ``PartialSource`` and analyse them too. Their entries are located in the partial, under the
    ///   name it was loaded by.
    /// - Returns: The analysis.
    public func analyze(followingPartials: Bool = false) -> TemplateAnalysis {
        var analyzer = Analyzer(self, followingPartials: followingPartials)
        return analyzer.run()
    }

    /// Walks the template's syntax tree with `visitor`, in source order.
    ///
    /// The walk keeps its own stack, so it takes no more native stack however deeply the template nests.
    ///
    /// - Parameter visitor: The visitor, called for every node.
    public func walk<Visitor: TemplateVisitor>(_ visitor: inout Visitor) {
        var walker = SyntaxWalker(self)
        while let event = walker.next() {
            switch event {
            case .enter(let node) where visitor.visit(node) == .skipChildren:
                walker.skipChildren()
            case .enter:
                break
            case .leave(let node):
                visitor.leave(node)
            case .action:
                break
            }
        }
    }
}
