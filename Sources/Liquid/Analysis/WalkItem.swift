/// One step of a walk: an element to visit, or a change of scope that only analysis acts on.
enum WalkItem: Sendable {
    case element(SyntaxElement)
    case action(AnalysisAction)
}
