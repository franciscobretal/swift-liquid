/// A step of analysis that is not a node: what a tag does to the variables in scope, or what a custom node asked
/// for.
enum AnalysisAction: Sendable {
    /// Reads the variables of an expression, located at `offset`.
    case read(ExpressionSource, offset: Int)
    /// Assigns a variable in the outermost scope.
    case assign(String)
    /// `increment` or `decrement` of a counter, at `offset`.
    case count(String, offset: Int)
    /// Opens a scope holding `names`.
    case pushScope([String])
    /// Closes the innermost scope.
    case popScope
    /// Starts code of which one branch, several or none may run: what is assigned in it is only possibly assigned.
    case beginChoice
    /// Ends one branch of the innermost choice.
    case endBranch
    /// Ends the innermost choice. When `exhaustive`, some branch always runs, so what every branch assigned is
    /// assigned after it.
    case endChoice(exhaustive: Bool)
    /// A partial a custom node renders, as `render` renders one.
    case renderPartial(CustomPartial)
    /// The end of the partial of the last ``renderPartial(_:)``.
    case leavePartial
}
