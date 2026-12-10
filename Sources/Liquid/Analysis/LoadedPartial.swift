/// A partial analysis asked the ``PartialSource`` for: the template, numbered in the walker, or why there is none.
enum LoadedPartial {
    case template(Int)
    case failed(AnalysisProblem.Kind, LiquidError?)
}
