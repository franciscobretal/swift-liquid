import Testing

@testable import Liquid

/// The keys analysis tells its entries apart by: equal only for entries that hold the same values, every string byte
/// for byte, however their parts would run together.
@Suite("Unique keys")
struct UniqueKeyTests {
    private static let here = TemplateLocation(templateName: "t", line: 1, column: 1, offset: 0)

    private func key(_ element: some UniqueKeyed, in name: Int = 0) -> String {
        var key = UniqueKey(name: name)
        element.write(into: &key)
        return key.text
    }

    private func expectDistinct(_ keys: [String], sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(Set(keys).count == keys.count, "\(keys)", sourceLocation: sourceLocation)
    }

    private func variable(_ components: [PathComponent], global: Bool = true, at location: TemplateLocation = here)
        -> VariableReference
    {
        VariableReference(lookup: VariableLookup(components), isGlobal: global, location: location)
    }

    private func render(_ arguments: [(String, ExpressionSummary)], name: String? = "p") -> PartialReference {
        PartialReference(
            kind: .render, name: name, binding: nil, alias: nil,
            arguments: arguments.map { PartialReference.Argument(name: $0.0, value: $0.1) }, location: Self.here)
    }

    private func literal(_ value: LiquidValue) -> ExpressionSummary {
        ExpressionSummary(kind: .literal(value), filters: [], variables: [])
    }

    @Test func variablesWhosePartsRunTogetherAreToldApart() {
        let keys = [
            variable([.key("ab")]), variable([.key("a"), .key("b")]), variable([.key("a:b")]),
            variable([.key("1:a")]), variable([.key("a"), .index(1)]), variable([.key("a"), .dynamic]),
            variable([.key("a")], global: false), variable([.key("é")]), variable([.key("e\u{301}")]),
            variable([.key("a")], at: TemplateLocation(templateName: "t", line: 1, column: 2, offset: 1)),
        ].map { key($0) }
        expectDistinct(keys + [key(variable([.key("a")]), in: 1)])
        #expect(key(variable([.key("é")])) == key(variable([.key("é")])))
    }

    @Test func literalsOfEveryKindAreToldApart() {
        let values: [LiquidValue] = [
            .null, .bool(true), .bool(false), .int(1), .double(1), .double(-0.0), .double(0), .string("1"),
            .string(""), .array([1]), .safe("1"),
        ]
        expectDistinct(values.map { key(render([("a", literal($0))])) })
        #expect(key(render([("a", literal([1, 2]))])) == key(render([("a", literal([1, 2]))])))
    }

    @Test func partialReferencesAreToldApartByEveryPart() {
        let lookup = VariableLookup([.key("x")])
        let range = ExpressionSummary(
            kind: .range(lower: literal(1), upper: literal(2)), filters: [], variables: [])
        let keys = [
            render([]), render([], name: nil), render([("a", literal(1))]),
            render([("a", literal(1)), ("b", literal(1))]),
            render([("a", ExpressionSummary(kind: .variable(lookup), filters: ["upcase"], variables: [lookup]))]),
            render([("a", ExpressionSummary(kind: .variable(lookup), filters: [], variables: [lookup]))]),
            render([("a", range)]), render([("a", ExpressionSummary(kind: .empty, filters: [], variables: []))]),
            render([("a", ExpressionSummary(kind: .blank, filters: [], variables: []))]),
            render([("a", ExpressionSummary(kind: .condition, filters: [], variables: []))]),
            PartialReference(
                kind: .include, name: "p", binding: nil, alias: nil, arguments: [], location: Self.here),
            PartialReference(
                kind: .render, name: "p", binding: .with(literal(1)), alias: nil, arguments: [], location: Self.here),
            PartialReference(
                kind: .render, name: "p", binding: .for(literal(1)), alias: nil, arguments: [], location: Self.here),
            PartialReference(
                kind: .render, name: "p", binding: .for(literal(1)), alias: "q", arguments: [], location: Self.here),
        ].map { key($0) }
        expectDistinct(keys)
    }

    @Test func problemsAreToldApartByEveryPart() {
        let failure = LiquidError(kind: .syntax, message: "m", location: nil)
        let kinds: [AnalysisProblem.Kind] = [
            .partialNotFound, .partialFailed, .dynamicPartialName, .includeNotAllowed,
            .limitExceeded(.deadline), .limitExceeded(.renderScore),
        ]
        var problems = kinds.map { AnalysisProblem(kind: $0, partialName: "p", location: Self.here, error: nil) }
        problems += [
            AnalysisProblem(kind: .partialFailed, partialName: nil, location: Self.here, error: nil),
            AnalysisProblem(kind: .partialFailed, partialName: "p", location: Self.here, error: failure),
            AnalysisProblem(
                kind: .partialFailed, partialName: "p", location: Self.here,
                error: LiquidError(kind: .syntax, message: "m", location: Self.here)),
            AnalysisProblem(
                kind: .partialFailed, partialName: "p", location: Self.here,
                error: LiquidError(kind: .render, message: "m", location: nil)),
        ]
        expectDistinct(problems.map { key($0) })
    }

    @Test func filtersAndTagsAreToldApartByNameAndPlace() {
        let next = TemplateLocation(templateName: "t", line: 1, column: 2, offset: 1)
        let filters = [
            key(FilterReference(name: "a", location: Self.here)), key(FilterReference(name: "b", location: Self.here)),
            key(FilterReference(name: "a", location: next)),
            key(FilterReference(name: "a", location: Self.here), in: 1),
        ]
        let tags = [
            key(TagReference(name: "a", location: Self.here)), key(TagReference(name: "a", location: next)),
            key(TagReference(name: "a", location: Self.here), in: 1),
        ]
        expectDistinct(filters)
        expectDistinct(tags)
    }

    /// A template's name, which may be as long as a source, is written as its number, not copied into every key.
    @Test func aLocationIsKeyedByTheNumberOfItsTemplatesName() {
        let long = TemplateLocation(templateName: String(repeating: "n", count: 400_000), line: 1, column: 1, offset: 0)
        #expect(key(variable([.key("a")], at: long)).utf8.count < 32)
        #expect(key(variable([.key("a")], at: long), in: 3) == key(variable([.key("a")]), in: 3))
    }

    /// Every stored property of an entry is in its key: a property added to one of these types fails here until its
    /// key writes it too.
    @Test func everyKeyedTypeHasTheFieldsItsKeyWrites() {
        let summary = ExpressionSummary(kind: .empty, filters: [], variables: [])
        let error = LiquidError(kind: .syntax, message: "m", location: Self.here)
        let fields: [(Any, Int)] = [
            (variable([.key("a")]), 3), (FilterReference(name: "f", location: Self.here), 2),
            (TagReference(name: "t", location: Self.here), 2), (render([("a", summary)]), 6),
            (PartialReference.Argument(name: "a", value: summary), 2), (summary, 3),
            (AnalysisProblem(kind: .partialFailed, partialName: "p", location: Self.here, error: error), 4),
            (error, 3), (Self.here, 4),
        ]
        for (value, count) in fields {
            #expect(Mirror(reflecting: value).children.count == count, "\(type(of: value))")
        }
    }
}
