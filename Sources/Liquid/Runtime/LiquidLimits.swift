/// The bounds every parse and render runs within. Every limit is on by default.
///
/// Start from ``default`` and change what you need:
///
/// ```swift
/// var limits = LiquidLimits.default
/// limits.maxSourceBytes = 64 * 1024
/// limits.maxParseDepth = 40
/// ```
///
/// Breaching a limit throws a ``LiquidError`` of kind ``LiquidError/Kind/limitExceeded(_:)``, whose ``LimitKind``
/// names the limit. Parsing enforces ``maxSourceBytes`` and ``maxParseDepth``; rendering, and the standard filters
/// for ``maxAssignBytes``, enforce the others as the work happens. A render can override the environment's limits with ``RenderOptions/limits``.
public struct LiquidLimits: Sendable, Hashable {
    /// The largest template source accepted, in UTF-8 bytes, checked before lexing. Default 1 MiB.
    public var maxSourceBytes: Int
    /// The deepest nesting of blocks, and separately of expressions, the parser accepts. Default 100.
    ///
    /// Values above ``maxSafeParseDepth`` act as ``maxSafeParseDepth``.
    public var maxParseDepth: Int
    /// The deepest chain of `render` and `include` a render may enter. Default 32.
    ///
    /// A partial may render itself, as in Shopify; recursion that does not end fails at this depth. Independently of
    /// this limit, a render fails when partials and the blocks inside them nest so deeply that they could exhaust the
    /// stack.
    public var maxPartialDepth: Int
    /// The total loop iterations across one render. Default 1,000,000.
    public var maxLoopIterations: Int
    /// The total work of one render, in points. Default 10,000,000.
    ///
    /// One point for each node evaluated, loop iteration, comparison, `when` value and filter call, plus one for each
    /// 32 bytes of text written, compared, searched or measured, and of a name or key hashed, each 4 bytes of partial
    /// source parsed or of a collection a filter reads as text, each element of a value walked and each scope a
    /// variable read searches past the first two, and 16 each time a partial is entered, so that a point costs about
    /// the same time whatever the work.
    public var maxRenderScore: Int
    /// The largest output of one render, in UTF-8 bytes. Default 8 MiB.
    public var maxOutputBytes: Int
    /// The memory `assign` and `capture` may build in one render, in UTF-8 bytes, and the largest value one filter
    /// call may build. Default 8 MiB.
    ///
    /// Every value an `assign` or `capture` stores adds to a total for the render, which overwriting a variable does
    /// not reduce. A value a filter returns is checked on its own. A string counts its UTF-8 bytes; an array or object
    /// counts each element as the memory of one value.
    public var maxAssignBytes: Int
    /// The longest one render, or one analysis, may run, or `nil` for no time limit. Default 5 seconds.
    ///
    /// The render score bounds a render's work in proportion to what it does; this is the backstop for what the score
    /// cannot see, such as time spent in your drops, filters and ``PartialSource``, or a machine that is busy. A
    /// realistic page renders in well under 100 ms in a release build, and a render that spends the whole default
    /// score takes about 1.5 s, so the default leaves room for both on a slower machine and stops a runaway render
    /// within seconds. Set a shorter one, per environment or with ``RenderOptions/deadline``, when a response must
    /// arrive sooner.
    ///
    /// The clock is checked each time the render score crosses a multiple of 1,024, every 64 loop iterations, after
    /// each call to the ``PartialSource``, and while a standard filter reads many elements, so a render stops soon
    /// after its time runs out.
    public var maxRenderDuration: Duration?

    /// Creates limits, each defaulting to the safe value documented on its property.
    ///
    /// - Parameters:
    ///   - maxSourceBytes: The largest template source, in UTF-8 bytes.
    ///   - maxParseDepth: The deepest nesting of blocks, and separately of expressions; at most
    ///     ``maxSafeParseDepth`` takes effect.
    ///   - maxPartialDepth: The deepest chain of `render` and `include`.
    ///   - maxLoopIterations: The total loop iterations of one render.
    ///   - maxRenderScore: The total work of one render.
    ///   - maxOutputBytes: The largest output of one render, in UTF-8 bytes.
    ///   - maxAssignBytes: The memory `assign` and `capture` may build in one render, and the largest value one
    ///     filter call may build, in UTF-8 bytes.
    ///   - maxRenderDuration: The longest one render may run, or `nil` for no time limit.
    public init(
        maxSourceBytes: Int = 1 << 20,
        maxParseDepth: Int = 100,
        maxPartialDepth: Int = 32,
        maxLoopIterations: Int = 1_000_000,
        maxRenderScore: Int = 10_000_000,
        maxOutputBytes: Int = 8 << 20,
        maxAssignBytes: Int = 8 << 20,
        maxRenderDuration: Duration? = .seconds(5)
    ) {
        self.maxSourceBytes = maxSourceBytes
        self.maxParseDepth = maxParseDepth
        self.maxPartialDepth = maxPartialDepth
        self.maxLoopIterations = maxLoopIterations
        self.maxRenderScore = maxRenderScore
        self.maxOutputBytes = maxOutputBytes
        self.maxAssignBytes = maxAssignBytes
        self.maxRenderDuration = maxRenderDuration
    }

    /// The largest ``maxParseDepth`` the parser honours: 128.
    ///
    /// Parsing an expression, and freeing a parsed template, take native stack in proportion to nesting. At this
    /// depth both fit in a 512 KiB stack, the size of a secondary thread on Darwin, in debug builds too, with blocks
    /// and expressions each at the limit at once.
    public static let maxSafeParseDepth = 128

    /// Every limit at its default.
    public static let `default` = LiquidLimits()
}
