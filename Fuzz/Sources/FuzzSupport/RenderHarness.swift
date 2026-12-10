import Foundation
import Liquid

/// Parses and renders the input, with partials cut from it, hostile data and tight limits, and checks what the
/// documentation promises of rendering.
///
/// - Rendering never traps and throws only a located `LiquidError`.
/// - The same template rendered twice with the same data gives the same output, or the same error.
/// - The output is never larger than ``LiquidLimits/maxOutputBytes``, and no string the render builds is larger than
///   ``LiquidLimits/maxAssignBytes`` (checked by a probe filter on every output, in half the runs).
/// - Raising the render limits never turns a render that finishes into one that fails, nor changes its output; and
///   a render stopped by ``LimitKind/outputBytes`` writes more than the limit when the limit is raised.
/// - With HTML escaping on, and no `<` anywhere in the template and its partials, nothing in the data reaches the
///   output as markup.
public enum RenderHarness {
    struct Setup {
        let environment: Environment
        let globals: [String: LiquidValue]
        let options: RenderOptions
        let limits: LiquidLimits
        let document: FuzzDocument
    }

    /// Runs one input.
    public static func run(_ bytes: [UInt8]) {
        var input = FuzzInput(bytes)
        let mode = input.pick([SyntaxMode.lax, .strict, .warn])
        let escaping = input.pick([OutputEscaping.none, .html])
        let undefined = input.pick([UndefinedMode.lenient, .strict])
        let allowsInclude = input.flag()
        let probes = input.flag()
        let seed = UInt64(input.byte())
        let utcOffset = input.pick([0, 3_600, -34_200, RenderOptions.maxUTCOffset])
        let limits = FuzzLimits.tight(&input)
        let document = FuzzDocument(input.restText())
        let sourceBytes = ([document.template] + document.partials).map(\.utf8.count).max() ?? 0
        let environment = Environment(
            limits: limits, syntax: mode, undefined: undefined, outputEscaping: escaping,
            filters: [SizeProbe.filter(sourceBytes: sourceBytes)], partials: FuzzPartials(document.partials),
            allowsInclude: allowsInclude)
        let source = probes ? SizeProbe.instrument(document.template) : document.template
        guard case .finished(let template) = Outcome({ try environment.parse(source, name: "main") }) else {
            return
        }
        let globals = HostileData.globals(for: ([document.template] + document.partials).joined(), seed: seed)
        let setup = Setup(
            environment: environment, globals: globals,
            options: RenderOptions(now: 1_700_000_000.5, utcOffset: utcOffset), limits: limits, document: document)
        check(template, setup)
    }

    static func render(_ template: Template, _ setup: Setup, limits: LiquidLimits? = nil) -> Outcome<String> {
        var options = setup.options
        options.limits = limits
        return Outcome { try template.render(setup.globals, options: options) }
    }

    private static func check(_ template: Template, _ setup: Setup) {
        let outcome = render(template, setup)
        Invariant.check(outcome == render(template, setup), "renders differently the second time")
        if let output = outcome.result {
            Invariant.check(
                output.utf8.count <= setup.limits.maxOutputBytes,
                "\(output.utf8.count) bytes written past the limit of \(setup.limits.maxOutputBytes)")
            checkEscaping(output, setup)
        }
        checkLooserLimits(template, setup, outcome)
    }

    private static func checkLooserLimits(_ template: Template, _ setup: Setup, _ outcome: Outcome<String>) {
        guard outcome.error == nil || outcome.breachedLimit == .outputBytes else {
            return
        }
        let loose = render(template, setup, limits: FuzzLimits.loosened(setup.limits))
        if let output = outcome.result {
            Invariant.check(loose == .finished(output), "higher limits render differently: \(loose)")
        } else if let output = loose.result {
            Invariant.check(
                output.utf8.count > setup.limits.maxOutputBytes,
                "stopped at \(setup.limits.maxOutputBytes) output bytes, but writes \(output.utf8.count)")
        }
    }

    private static func checkEscaping(_ output: String, _ setup: Setup) {
        let sources = [setup.document.template] + setup.document.partials
        guard setup.environment.outputEscaping == .html, !sources.contains(where: { $0.contains("<") }) else {
            return
        }
        let range = NSRange(output.startIndex..., in: output)
        let rest = engineMarkup?.stringByReplacingMatches(in: output, range: range, withTemplate: "") ?? output
        Invariant.check(!rest.contains("<"), "data reached the output as markup: \(output.prefix(500))")
    }

    /// The markup the engine writes itself: `tablerow`'s rows and cells, and `newline_to_br`'s breaks.
    private static let engineMarkup = try? NSRegularExpression(pattern: #"</?t[rd]( class="(row|col)\d+")?>|<br />"#)
}
