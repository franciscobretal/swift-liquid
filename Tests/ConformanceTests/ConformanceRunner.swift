import Liquid

/// How a conformance case runs, and whether what it gives is what Shopify gives.
enum ConformanceRunner {
    /// The environment a case runs in: Shopify's behaviour, in the case's syntax mode, never escaping output, with the
    /// case's partials.
    static func environment(for test: ConformanceCase) -> Environment {
        Environment(syntax: test.syntax, outputEscaping: .none, partials: test.partials)
    }

    /// Parses and renders `test` through the public API, at the case's moment so date filters are reproducible.
    static func run(_ test: ConformanceCase) -> ConformanceOutcome {
        let template: Template
        do {
            template = try environment(for: test).parse(test.template, name: test.name)
        } catch {
            return .failed(.parse, error)
        }
        do {
            return .rendered(try template.render(test.data, options: RenderOptions(now: test.now)))
        } catch {
            return .failed(.render, error)
        }
    }

    /// Why `outcome` is not what `test` expects, or `nil` when it is: a case where Shopify raises must fail, at
    /// either stage, with a ``LiquidError`` that is not a limit, and at the expected line when one is given; any
    /// other case must render Shopify's output.
    static func mismatch(_ test: ConformanceCase, _ outcome: ConformanceOutcome) -> String? {
        switch (test.expectation, outcome) {
        case (.error, .rendered(let output)):
            return "expected an error, rendered \(output.debugDescription)"
        case (.error(let line), .failed(let stage, let error)):
            return errorMismatch(error, line: line).map { "failed to \(stage.rawValue) \($0): \(error)" }
        case (_, .failed(let stage, let error)):
            return "failed to \(stage.rawValue): \(error)"
        case (.output(let results), .rendered(let output)):
            return outputMismatch(results, output)
        case (.outputMatching(let pattern), .rendered(let output)):
            return OutputPattern.matches(pattern, output)
                ? nil : "expected output matching \(pattern.debugDescription), rendered \(output.debugDescription)"
        }
    }

    private static func outputMismatch(_ results: [String], _ output: String) -> String? {
        guard !results.isEmpty else {
            return "the suite gives no expected output; rendered \(output.debugDescription)"
        }
        guard results.contains(output) else {
            return "expected \(results.map(\.debugDescription).joined(separator: " or ")), rendered "
                + output.debugDescription
        }
        return nil
    }

    /// Why `error` is not one Shopify would raise for the template, or `nil` when it is: a ``LiquidError`` other
    /// than a breached limit, at `line` when one is given. A nesting limit counts, because Shopify has one too: it
    /// raises `Nesting too deep` where blocks or partials nest past 100 levels.
    private static func errorMismatch(_ error: any Error, line: Int?) -> String? {
        guard let error = error as? LiquidError, !isResourceLimit(error.kind) else {
            return "for another reason"
        }
        guard let line, error.location?.line != line else {
            return nil
        }
        return "at line \(error.location.map { String($0.line) } ?? "unknown"), not \(line)"
    }

    private static func isResourceLimit(_ kind: LiquidError.Kind) -> Bool {
        switch kind {
        case .limitExceeded(.parseDepth), .limitExceeded(.partialDepth): false
        case .limitExceeded: true
        default: false
        }
    }

    /// Why the skip list should not hold `entry`: it names no case in `tests`, the case now passes, it fails at
    /// another stage than the entry gives, or the entry gives no reason. Empty when the entry is right.
    static func problems(with entry: SkippedCase, in tests: [String: ConformanceCase]) -> [String] {
        guard let test = tests[entry.name] else {
            return ["no such test"]
        }
        let outcome = run(test)
        var problems: [String] = []
        if mismatch(test, outcome) == nil {
            problems.append("now passes, remove it from the skip list")
        }
        if outcome.failedStage != entry.fails {
            problems.append("fails at \(outcome.failedStage?.rawValue ?? "no stage"), not where the entry says")
        }
        if entry.reason.isEmpty {
            problems.append("no reason given")
        }
        return problems
    }
}
