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
    /// and a valid one must render Shopify's output.
    static func mismatch(_ test: GoldenCase, _ outcome: GoldenOutcome) -> String? {
        switch outcome {
        case .rendered(let output) where test.expectsError:
            return "expected an error, rendered \(output.debugDescription)"
        case .rendered(let output) where output != test.result:
            return "expected \((test.result ?? "").debugDescription), rendered \(output.debugDescription)"
        case .failed(let stage, let error) where !test.expectsError:
            return "failed to \(stage.rawValue): \(error)"
        default:
            return nil
        }
    }

    static func load<Value: Decodable>(_ type: Value.Type, _ resource: String) throws -> Value {
        let url = try #require(
            Bundle.module.url(forResource: resource, withExtension: "json", subdirectory: "Resources"))
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
}
