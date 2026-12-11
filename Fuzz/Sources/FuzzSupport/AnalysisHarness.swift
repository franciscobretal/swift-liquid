import Liquid

/// Parses the input and analyses it, following partials cut from it, and checks what the documentation promises
/// of analysis.
///
/// - Analysis never traps, whatever the template, its partials and the limits.
/// - Analysing the same template twice gives the same result, and so does walking it.
/// - Every entry is located in the template or in a partial it reached, at a line and column that count from 1.
/// - Analysis without following partials never asks for one, so it reports no problem; following them only adds
///   filters, tags and partials to what the template alone uses.
public enum AnalysisHarness {
    /// Runs one input.
    public static func run(_ bytes: [UInt8]) {
        var input = FuzzInput(bytes)
        let mode = input.pick([SyntaxMode.lax, .strict, .warn])
        let allowsInclude = input.flag()
        let limits = FuzzLimits.tight(&input)
        let document = FuzzDocument(input.restText())
        let environment = try? Environment(
            limits: limits, syntax: mode, tags: RenderHarness.customTags, partials: FuzzPartials(document.partials),
            allowsInclude: allowsInclude)
        guard let environment,
            case .finished(let template) = Outcome({ try environment.parse(document.template, name: "main") })
        else {
            return
        }
        Invariant.check(SyntaxDump.of(template) == SyntaxDump.of(template), "walks differently the second time")
        let local = template.analyze()
        Invariant.check(local.problems.isEmpty, "problems without following partials: \(local.problems)")
        Invariant.check(local == template.analyze(), "analyses differently the second time")
        let followed = template.analyze(followingPartials: true)
        Invariant.check(followed == template.analyze(followingPartials: true), "follows differently the second time")
        checkLocations(followed)
        checkFollowingAddsOnly(local, followed)
    }

    private static func checkFollowingAddsOnly(_ local: TemplateAnalysis, _ followed: TemplateAnalysis) {
        Invariant.check(Set(local.filters).isSubset(of: followed.filters), "following partials loses filters")
        Invariant.check(Set(local.tags).isSubset(of: followed.tags), "following partials loses tags")
        Invariant.check(Set(local.partials).isSubset(of: followed.partials), "following partials loses partials")
    }

    private static func checkLocations(_ analysis: TemplateAnalysis) {
        let locations =
            analysis.variables.map(\.location) + analysis.filters.map(\.location) + analysis.tags.map(\.location)
            + analysis.partials.map(\.location) + analysis.problems.map(\.location)
        for location in locations {
            Invariant.check(location.line >= 1 && location.column >= 1 && location.offset >= 0, "bad \(location)")
        }
    }
}
