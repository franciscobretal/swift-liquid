import Liquid

/// One case of Shopify's liquid-spec, as the conversion script wrote it into the vendored file.
struct LiquidSpecCase: Sendable {
    /// The moment liquid-spec freezes the clock at for every case: 2024-01-01 00:01:58 UTC.
    static let now: Double = 1_704_067_318

    let name: String
    /// The suite the case comes from, such as `basics`, and its file in that suite.
    let suite: String
    let file: String
    let template: String
    /// The globals, with liquid-spec's `instantiate:` test objects still written as it writes them.
    let environment: LiquidValue
    /// The partials by file name, or `nil` when the case has no file system.
    let filesystem: [String: String]?
    let expectation: ConformanceExpectation
    /// The parse modes the case declares; empty when it declares none.
    let errorModes: [String]
    /// Whether the case renders errors into the output instead of raising them.
    let rendersErrorsInline: Bool
    /// The capabilities the case needs, as liquid-spec names them.
    let features: Set<String>
    /// Why the case's data could not be written as JSON, when it could not.
    let unportable: String?

    /// The case `value` describes, or `nil` when it has no name or template.
    init?(_ value: LiquidValue) {
        guard case .object(let test) = value, let name = SuiteValues.string(test["name"]),
            let template = SuiteValues.string(test["template"])
        else {
            return nil
        }
        self.name = name
        self.template = template
        suite = SuiteValues.string(test["suite"]) ?? ""
        file = SuiteValues.string(test["file"]) ?? ""
        environment = test["environment"] ?? .null
        filesystem = test["filesystem"].map { SuiteValues.dictionary($0).compactMapValues(SuiteValues.string) }
        expectation = Self.expectation(test)
        errorModes = SuiteValues.strings(test["error_modes"]) ?? []
        rendersErrorsInline = test["render_errors"] == .bool(true)
        features = Set(SuiteValues.strings(test["features"]) ?? [])
        unportable = SuiteValues.string(test["unportable"])
    }

    /// An error when the case gives `parse_error` or `render_error` patterns, whose wording is Ruby's and is not
    /// compared; otherwise its exact output, or the pattern its output matches.
    private static func expectation(_ test: LiquidObject) -> ConformanceExpectation {
        let errors = SuiteValues.dictionary(test["errors"])
        if let error = expectedError(errors) {
            return .error(error)
        }
        if let pattern = SuiteValues.string(test["expected_pattern"]) {
            return .outputMatching(pattern)
        }
        return .output(SuiteValues.string(test["expected"]).map { [$0] } ?? [])
    }

    /// The error the case expects when it gives `parse_error` or `render_error` patterns: at that stage, at the line
    /// given, with the patterns as its message fragments.
    private static func expectedError(_ errors: [String: LiquidValue]) -> ExpectedError? {
        let stage: FailureStage
        let patterns: LiquidValue
        if let parse = errors["parse_error"] {
            (stage, patterns) = (.parse, parse)
        } else if let render = errors["render_error"] {
            (stage, patterns) = (.render, render)
        } else {
            return nil
        }
        guard case .int(let line) = errors["line"] else {
            return ExpectedError(stage: stage, messages: SuiteValues.strings(patterns) ?? [])
        }
        return ExpectedError(stage: stage, line: line, messages: SuiteValues.strings(patterns) ?? [])
    }

    /// The modes the case runs in, as liquid-spec picks them for an engine that parses strict and lax: a case that
    /// declares no mode runs in the strictest, strict; one that declares several runs once in strict, if it declares
    /// it, and once in lax, if it declares that. A case declaring only modes this library lacks runs in none.
    var syntaxModes: [SyntaxMode] {
        let declared = declaredModes
        guard !declared.isEmpty else {
            return [.strict]
        }
        return [("strict", SyntaxMode.strict), ("lax", .lax)].filter { declared.contains($0.0) }.map(\.1)
    }

    /// The modes the case declares; a case without `error_modes` declares the ones its parse features name, as
    /// liquid-spec reads older cases.
    private var declaredModes: [String] {
        guard errorModes.isEmpty else {
            return errorModes
        }
        return ["strict2", "strict", "lax"].filter { features.contains("\($0)_parsing") }
    }

    /// The case as it runs in each of its modes. A case declaring more than one mode names each run after its mode,
    /// as liquid-spec does: `name [error_mode=lax]`.
    var runs: [ConformanceCase] {
        let labelled = declaredModes.count > 1
        let data = SuiteValues.dictionary(LiquidSpecObjects.resolve(environment))
        return syntaxModes.map { mode in
            ConformanceCase(
                name: labelled ? "\(name) [error_mode=\(mode == .lax ? "lax" : "strict")]" : name,
                template: template, data: data, partials: LiquidSpecFileSystem(files: filesystem ?? [:]),
                syntax: mode, now: Self.now, expectation: expectation)
        }
    }
}
