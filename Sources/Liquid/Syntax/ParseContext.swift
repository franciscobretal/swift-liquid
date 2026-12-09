/// What every part of one parse shares: the source, the environment, the warnings collected so far, and the table
/// that turns offsets into lines and columns when something has to be reported.
final class ParseContext {
    /// How many warnings a template keeps. Past it they are only counted, so a hostile template cannot make the
    /// parser store one per tag.
    static let maxStoredWarnings = 100

    let source: [UInt8]
    let templateName: String
    let environment: Environment
    let maxDepth: Int
    private var storedWarnings: [ParseFailure] = []
    private(set) var omittedWarningCount = 0
    private var locations: LocationResolver

    init(source: [UInt8], templateName: String, environment: Environment) {
        self.source = source
        self.templateName = templateName
        self.environment = environment
        maxDepth = min(environment.limits.maxParseDepth, LiquidLimits.maxSafeParseDepth)
        locations = LocationResolver(source: source, templateName: templateName)
    }

    func text(_ range: Range<Int>) -> String {
        String(decoding: source[range], as: UTF8.self)
    }

    func matches(_ range: Range<Int>, _ keyword: [UInt8]) -> Bool {
        range.count == keyword.count && source[range].elementsEqual(keyword)
    }

    func isBlank(_ range: Range<Int>) -> Bool {
        source[range].allSatisfy(ASCII.isWhitespace)
    }

    // MARK: Locations and errors

    func location(at offset: Int) -> TemplateLocation {
        locations.location(at: offset)
    }

    /// `failure` as the host sees it, with its line and column.
    func error(_ failure: ParseFailure) -> LiquidError {
        LiquidError(kind: failure.kind, message: failure.message, location: location(at: failure.offset))
    }

    /// The warnings kept, located, in the order they were recorded.
    var warnings: [LiquidError] {
        storedWarnings.map(error)
    }

    func depthExceeded(at offset: Int) -> ParseFailure {
        ParseFailure(
            kind: .limitExceeded(.parseDepth), message: "Nesting too deep: the limit is \(maxDepth) levels",
            offset: offset)
    }

    // MARK: Syntax modes

    /// The filter called by the name at `name`. An undefined one is an error in strict mode, and otherwise a filter
    /// that returns its input, with a warning in warn mode.
    func resolveFilter(named name: Range<Int>) throws -> Filter {
        let filterName = text(name)
        if let filter = environment.filters[filterName] {
            return filter
        }
        try tolerate(
            ParseFailure(kind: .undefinedFilter, message: "Undefined filter '\(filterName)'", offset: name.lowerBound))
        return Filter.undefined(named: filterName)
    }

    /// Runs `strict`; on a syntax error, throws it in strict mode, or recovers with `lax` (recording the error as a
    /// warning in warn mode). Warnings the failed strict attempt recorded are dropped. Limit errors are never
    /// recovered from.
    func withLaxFallback<Result>(strict: () throws -> Result, lax: () throws -> Result) throws -> Result {
        let saved = (stored: storedWarnings.count, omitted: omittedWarningCount)
        do {
            return try strict()
        } catch let failure as ParseFailure where failure.kind == .syntax {
            storedWarnings.removeSubrange(saved.stored...)
            omittedWarningCount = saved.omitted
            try tolerate(failure)
            return try lax()
        }
    }

    /// For the tags Shopify reads with its lax regexes in every mode: runs `lax`, except in warn mode, where it runs
    /// `strict` first so that markup the strict grammar rejects is recorded as a warning.
    func withShopifyLaxReading<Result>(strict: () throws -> Result, lax: () throws -> Result) throws -> Result {
        guard environment.syntax == .warn else {
            return try lax()
        }
        return try withLaxFallback(strict: strict, lax: lax)
    }

    /// Records a problem lax and warn modes accept, throwing it in strict mode.
    func tolerate(_ failure: @autoclosure () -> ParseFailure) throws {
        switch environment.syntax {
        case .strict: throw failure()
        case .warn: warn(failure)
        case .lax: break
        }
    }

    private func warn(_ failure: () -> ParseFailure) {
        guard storedWarnings.count < Self.maxStoredWarnings else {
            omittedWarningCount += 1
            return
        }
        storedWarnings.append(failure())
    }
}
