/// Everything one render changes as it goes: the scopes, the counters that enforce the limits, and the registers of
/// `cycle`, `increment`, `ifchanged` and `offset: continue`. It is created per render and never shared.
struct RenderState {
    /// How often, in render-score points, the deadline is checked against the clock.
    static let deadlineCheckInterval = 1_024

    let limits: LiquidLimits
    let deadline: ContinuousClock.Instant?
    let filterContext: FilterContext
    let escapesHTML: Bool

    /// The template whose nodes are rendering, for error locations.
    var template: Template
    /// The offset of the tag or output reached, for error locations.
    var offset = 0

    var renderScore = 0
    var loopIterations = 0
    /// How many block bodies are open, across partials.
    var nesting = 0
    /// The names of the partials being rendered, outermost first.
    var partials: [String] = []
    /// Whether `include` may run here: not inside a partial that `render` entered, as in Shopify.
    var includeAllowed = true

    /// The scopes of the current template, outermost first. `assign` and `capture` write to the first.
    var frames = [Frame()]
    /// `increment` and `decrement` counters, which `render` starts afresh and `include` shares.
    var counters: [String: Int] = [:]
    /// The loops being rendered, outermost first.
    var loops: [LoopState] = []
    /// The first of ``loops`` that a loop starting now may have as its `parentloop`.
    var loopBase = 0
    var cycles: [CycleKey: Int] = [:]
    var forOffsets: [String: Int] = [:]
    var lastIfchanged: String?

    init(template: Template, limits: LiquidLimits, deadline: ContinuousClock.Instant?, filterContext: FilterContext) {
        self.template = template
        self.limits = limits
        self.deadline = deadline
        self.filterContext = filterContext
        escapesHTML = template.environment.outputEscaping == .html
    }
}
