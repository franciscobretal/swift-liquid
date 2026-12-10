import Foundation
import Liquid
import Testing

/// The vendored Golden Liquid suite, the list of tests skipped from it, and how a test runs.
enum GoldenResources {
    /// The environment a test runs in: Shopify's behaviour, lax unless the test is tagged `strict`, never escaping
    /// output, with the test's partials.
    static func environment(for test: GoldenCase) -> Environment {
        Environment(
            syntax: test.isStrict ? .strict : .lax, outputEscaping: .none,
            partials: GoldenPartials(sources: test.partials))
    }

    /// Parses and renders `test` through the public API, at a fixed moment so date filters are reproducible.
    static func run(_ test: GoldenCase) -> GoldenOutcome {
        let template: Template
        do {
            template = try environment(for: test).parse(test.template, name: test.name)
        } catch {
            return .failed(.parse, error)
        }
        do {
            return .rendered(try template.render(test.data, options: RenderOptions(now: 0)))
        } catch {
            return .failed(.render, error)
        }
    }

    /// Why `outcome` is not what `test` expects, or `nil` when it is: an invalid test must fail, at either stage,
    /// with a ``LiquidError`` that is not a limit, and a valid one must render one of Shopify's outputs.
    static func mismatch(_ test: GoldenCase, _ outcome: GoldenOutcome) -> String? {
        switch outcome {
        case .rendered(let output):
            return outputMismatch(test, output)
        case .failed(let stage, let error) where !test.expectsError:
            return "failed to \(stage.rawValue): \(error)"
        case .failed(let stage, let error):
            return isTemplateError(error) ? nil : "failed to \(stage.rawValue) for another reason: \(error)"
        }
    }

    private static func outputMismatch(_ test: GoldenCase, _ output: String) -> String? {
        guard !test.expectsError else {
            return "expected an error, rendered \(output.debugDescription)"
        }
        guard !test.results.isEmpty else {
            return "the suite gives no expected output; rendered \(output.debugDescription)"
        }
        guard test.results.contains(output) else {
            return "expected \(test.results.map(\.debugDescription).joined(separator: " or ")), rendered "
                + output.debugDescription
        }
        return nil
    }

    /// Whether `error` is one Shopify would raise for the template: a ``LiquidError`` other than a breached limit.
    private static func isTemplateError(_ error: any Error) -> Bool {
        guard let error = error as? LiquidError else {
            return false
        }
        if case .limitExceeded = error.kind {
            return false
        }
        return true
    }

    /// Why the skip list should not hold `entry`: it names no test in `tests`, the test now passes, it fails at
    /// another stage than the entry gives, or the entry gives no reason. Empty when the entry is right.
    static func problems(with entry: SkippedCase, in tests: [String: GoldenCase]) -> [String] {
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

    /// The contents of `Resources/<resource>.json`.
    static func data(_ resource: String) throws -> Data {
        let url = try #require(
            Bundle.module.url(forResource: resource, withExtension: "json", subdirectory: "Resources"))
        return try Data(contentsOf: url)
    }

    static func load<Value: Decodable>(_ type: Value.Type, _ resource: String) throws -> Value {
        try JSONDecoder().decode(type, from: data(resource))
    }
}
