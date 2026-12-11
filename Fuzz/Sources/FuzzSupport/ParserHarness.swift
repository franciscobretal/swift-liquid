import Liquid

/// Parses the input in every syntax mode and checks what the documentation promises of parsing.
///
/// - Parsing never traps and throws only a located `LiquidError`.
/// - Parsing the same source twice gives the same tree, or the same error.
/// - A source over ``LiquidLimits/maxSourceBytes`` fails with that limit, and only such a source does.
/// - Raising ``LiquidLimits/maxParseDepth`` never turns a template that parses into one that does not, nor changes
///   its tree.
/// - The modes agree: a template `strict` accepts, `warn` accepts with the same tree; one `strict` rejects, `warn`
///   treats as `lax` does.
public enum ParserHarness {
    /// Runs one input.
    public static func run(_ bytes: [UInt8]) {
        var input = FuzzInput(bytes)
        let limits = FuzzLimits.tight(&input)
        let source = input.restText()
        var outcomes: [SyntaxMode: Outcome<[String]>] = [:]
        for mode in [SyntaxMode.strict, .warn, .lax] {
            let outcome = parse(source, mode, limits)
            Invariant.check(outcome == parse(source, mode, limits), "\(mode) parses differently the second time")
            checkSourceLimit(outcome, source, limits)
            checkDeeperLimit(outcome, source, mode, limits)
            outcomes[mode] = outcome
        }
        checkModesAgree(strict: outcomes[.strict], warn: outcomes[.warn], lax: outcomes[.lax])
    }

    static func parse(_ source: String, _ mode: SyntaxMode, _ limits: LiquidLimits) -> Outcome<[String]> {
        Outcome {
            let environment = try Environment(limits: limits, syntax: mode, tags: [FuzzVerbatimBlock.self])
            return SyntaxDump.of(try environment.parse(source, name: "fuzz"))
        }
    }

    private static func checkSourceLimit(_ outcome: Outcome<[String]>, _ source: String, _ limits: LiquidLimits) {
        let tooLarge = source.utf8.count > limits.maxSourceBytes
        Invariant.check(
            (outcome.breachedLimit == .sourceBytes) == tooLarge,
            "\(source.utf8.count) bytes against \(limits.maxSourceBytes) gave \(outcome)")
    }

    private static func checkDeeperLimit(
        _ outcome: Outcome<[String]>, _ source: String, _ mode: SyntaxMode, _ limits: LiquidLimits
    ) {
        guard case .finished(let tree) = outcome, limits.maxParseDepth < LiquidLimits.maxSafeParseDepth else {
            return
        }
        var deeper = limits
        deeper.maxParseDepth = LiquidLimits.maxSafeParseDepth
        let outcome = parse(source, mode, deeper)
        Invariant.check(outcome == .finished(tree), "\(mode) parses differently with a higher depth limit: \(outcome)")
    }

    private static func checkModesAgree(
        strict: Outcome<[String]>?, warn: Outcome<[String]>?, lax: Outcome<[String]>?
    ) {
        guard let strict, let warn, let lax, strict.breachedLimit != .sourceBytes else {
            return
        }
        if case .finished = strict {
            Invariant.check(warn == strict, "strict accepts what warn parses as \(String(describing: warn))")
            return
        }
        Invariant.check(
            (warn.error == nil) == (lax.error == nil) && warn.breachedLimit == lax.breachedLimit,
            "warn gives \(warn) where lax gives \(lax)")
    }
}
