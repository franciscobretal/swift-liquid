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

    /// The word that names the tag whose `{%` is at `offset`, after an optional `-` and whitespace.
    func tagName(at offset: Int) -> Range<Int> {
        var start = offset + 2
        if start < source.count && source[start] == ASCII.dash {
            start += 1
        }
        while start < source.count && ASCII.isWhitespace(source[start]) {
            start += 1
        }
        var end = start
        while end < source.count && ASCII.isWord(source[end]) {
            end += 1
        }
        return start..<end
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

    /// How many warnings are kept so far.
    var storedWarningCount: Int {
        storedWarnings.count
    }

    /// Moves the warnings recorded since `start` among the earlier ones by their offsets, leaving the earlier ones in
    /// their order: a custom block's markup is parsed after its body, but its warnings belong before the body's.
    func placeWarnings(recordedSince start: Int) {
        guard start < storedWarnings.count else {
            return
        }
        let recent = storedWarnings[start...]
        storedWarnings.removeSubrange(start...)
        for warning in recent {
            let position = storedWarnings.lastIndex { $0.offset <= warning.offset }.map { $0 + 1 } ?? 0
            storedWarnings.insert(warning, at: position)
        }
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

    /// For the tags Shopify reads with its lax regexes in every mode: runs `lax`. Warn mode first runs `strict`, only
    /// for the warnings of the strict grammar, and keeps what `lax` reads, as lax mode does: the strict attempt's
    /// warnings when it succeeds, or its error as a warning, and then the lax reading's, when it fails.
    ///
    /// The strict attempt only looks for warnings, so it decides nothing else: when it nests past the depth limit,
    /// its failure is recorded as a warning, as Shopify's warn mode records any error of its strict parser, and the
    /// lax reading, which checks the same limit on what it reads, decides, so warn mode accepts and rejects what the
    /// other modes do.
    func withShopifyLaxReading<Result>(strict: () throws -> Result, lax: () throws -> Result) throws -> Result {
        guard environment.syntax == .warn else {
            return try lax()
        }
        let saved = (stored: storedWarnings.count, omitted: omittedWarningCount)
        do {
            _ = try strict()
        } catch let failure as ParseFailure where failure.kind == .syntax {
            dropWarnings(since: saved)
            warn { failure }
            return try lax()
        } catch let failure as ParseFailure where failure.kind == .limitExceeded(.parseDepth) {
            dropWarnings(since: saved)
            warn { failure }
            return try lax()
        }
        let strictWarnings = (stored: storedWarnings.count, omitted: omittedWarningCount)
        let result = try lax()
        storedWarnings.removeSubrange(strictWarnings.stored...)
        omittedWarningCount = strictWarnings.omitted
        return result
    }

    private func dropWarnings(since saved: (stored: Int, omitted: Int)) {
        storedWarnings.removeSubrange(saved.stored...)
        omittedWarningCount = saved.omitted
    }

    /// Records a problem lax and warn modes accept, throwing it in strict mode.
    func tolerate(_ failure: @autoclosure () -> ParseFailure) throws {
        switch environment.syntax {
        case .strict: throw failure()
        case .warn: warn(failure)
        case .lax: break
        }
    }

    /// Records `failure` as a warning in warn mode, and does nothing in the other modes.
    func recordWarning(_ failure: ParseFailure) {
        guard environment.syntax == .warn else {
            return
        }
        warn { failure }
    }

    private func warn(_ failure: () -> ParseFailure) {
        guard storedWarnings.count < Self.maxStoredWarnings else {
            omittedWarningCount += 1
            return
        }
        storedWarnings.append(failure())
    }
}
