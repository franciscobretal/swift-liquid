/// Everything one render changes as it goes: the scopes, the counters that enforce the limits, and the registers of
/// `cycle`, `increment`, `ifchanged` and `offset: continue`. It is created per render and never shared.
struct RenderState {
    /// How often, in render-score points, the deadline is checked against the clock.
    static let deadlineCheckInterval = 1_024

    let deadline: Deadline?
    let filterContext: FilterContext
    let escapesHTML: Bool
    /// What watches the render enter and leave its partials.
    let observer: (any RenderObserver)?

    /// The template whose nodes are rendering, for error locations.
    var template: Template
    /// The offset of the tag or output reached, for error locations.
    var offset = 0

    /// Never more than ``LiquidLimits/maxRenderScore``, or 0 when that is negative.
    var renderScore = 0
    var loopIterations = 0
    /// The bytes `assign` and `capture` have assigned. Never more than ``LiquidLimits/maxAssignBytes``, or 0.
    var assignedBytes = 0
    /// How many block bodies are open, across partials.
    var nesting = 0
    /// The names of the partials being rendered, outermost first.
    var partials: [String] = []
    /// The partials loaded so far, by name, so that a partial rendered again, in a loop or by recursion, is asked
    /// for and parsed once per render.
    var loadedPartials: [ByteKey: Template] = [:]
    /// Whether `include` may run here: not inside a partial that `render` entered, as in Shopify.
    var includeAllowed = true

    /// The scopes of the current template, outermost first. `assign` and `capture` write to the first.
    var frames: [Frame]
    /// `increment` and `decrement` counters, which `render` starts afresh and `include` shares.
    var counters: [ByteKey: Int] = [:]
    /// The loops being rendered, outermost first.
    var loops: [LoopState] = []
    /// The first of ``loops`` that a loop starting now may have as its `parentloop`.
    var loopBase = 0
    /// The registers of `cycle`, `offset: continue` and `ifchanged`, which `render` starts afresh and `include` shares.
    var registers = Registers()
    /// The current scope's `self` object, once the scope has read `self`. `render` starts a partial without one, and
    /// `include` shares the caller's.
    var selfDrop: SelfDrop?
    /// The scopes set aside by `render` whose `self` object was read, outermost first, so a key read from that object
    /// inside the partial finds its scope.
    var outerScopes: [SelfScope] = []

    init(
        template: Template, deadline: Deadline?, filterContext: FilterContext, observer: (any RenderObserver)? = nil
    ) {
        self.template = template
        self.deadline = deadline
        self.filterContext = filterContext
        self.observer = observer
        escapesHTML = template.environment.outputEscaping == .html
        frames = [Frame()]
        registers.custom = filterContext.registers
    }

    /// A state whose only scope is empty, for the renderer that stands in while a custom node renders through a host.
    init(hollowIn template: Template, deadline: Deadline?, filterContext: FilterContext) {
        self.template = template
        self.deadline = deadline
        self.filterContext = filterContext
        observer = nil
        escapesHTML = false
        frames = [Frame()]
    }

    /// The render's limits: the environment's, or those the render was given.
    var limits: LiquidLimits {
        filterContext.limits
    }

    /// The points of render score still allowed.
    var remainingScore: Int {
        max(0, limits.maxRenderScore - renderScore)
    }

    /// The bytes `assign` and `capture` may still assign.
    var remainingAssignBytes: Int {
        max(0, limits.maxAssignBytes - assignedBytes)
    }
}
