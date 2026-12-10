import Foundation
import Liquid
import Testing

/// Every Golden Liquid filter case, rendered through the public API with Shopify's behaviour (no output escaping):
/// each must give Shopify's output, or fail where Shopify fails. The whole suite is rendered by the conformance
/// runner; this suite covers the filters until then.
@Suite("Golden Liquid filters")
struct GoldenFilterTests {
    struct Case {
        let name: String
        let template: String
        let data: [String: LiquidValue]
        let result: String?
        let invalid: Bool
        let strict: Bool
        let strict2: Bool

        init?(_ value: LiquidValue) {
            guard case .object(let test) = value, case .string(let name) = test["name"],
                case .string(let template) = test["template"]
            else {
                return nil
            }
            self.name = name
            self.template = template
            if case .object(let data) = test["data"] {
                self.data = Dictionary(data.map { ($0.key, $0.value) }) { first, _ in first }
            } else {
                self.data = [:]
            }
            if case .string(let result) = test["result"] {
                self.result = result
            } else {
                self.result = nil
            }
            invalid = test["invalid"] == .bool(true)
            let tags: [LiquidValue] = if case .array(let tags) = test["tags"] { tags } else { [] }
            strict = tags.contains(.string("strict"))
            strict2 = tags.contains(.string("strict2"))
        }
    }

    /// The Golden Liquid filter cases, read with their objects' keys in order.
    private static func filterCases() throws -> [Case] {
        let url = try #require(
            Bundle.module.url(forResource: "golden_liquid", withExtension: "json", subdirectory: "Resources"))
        let suite = try OrderedJSON.parse(String(decoding: try Data(contentsOf: url), as: UTF8.self))
        guard case .object(let root) = suite, case .array(let tests) = root["tests"] else {
            return []
        }
        return tests.compactMap(Case.init).filter { $0.name.hasPrefix("filters") && !$0.strict2 }
    }

    /// What rendering `test` gives: its output, or the error it throws. Every filter case parses: an invalid one
    /// fails only when it renders, as a filter's errors do in Shopify.
    private static func outcome(_ test: Case) throws -> Result<String, Error> {
        let environment = Environment(syntax: test.strict ? .strict : .lax, outputEscaping: .none)
        let template = try environment.parse(test.template, name: test.name)
        return Result { try template.render(test.data, options: RenderOptions(now: 0)) }
    }

    @Test func everyFilterCaseRendersAsShopifyDoes() throws {
        let tests = try Self.filterCases()
        for test in tests {
            let outcome: Result<String, Error>
            do {
                outcome = try Self.outcome(test)
            } catch {
                Issue.record("\(test.name): expected to parse, got \(error)")
                continue
            }
            switch outcome {
            case .success(let output) where test.invalid:
                Issue.record("\(test.name): expected an error, got \(output.debugDescription)")
            case .success(let output) where output != test.result:
                Issue.record(
                    "\(test.name): expected \((test.result ?? "").debugDescription), got \(output.debugDescription)")
            case .failure(let error) where !test.invalid:
                Issue.record("\(test.name): unexpected error \(error)")
            default:
                continue
            }
        }
        #expect(tests.count > 600)
    }
}
