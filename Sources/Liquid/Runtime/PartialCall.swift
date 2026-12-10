/// A `render` or `include` ready to run: the partial loaded and the values it receives evaluated.
struct PartialCall {
    /// The partial.
    let partial: Template
    /// The name it was loaded by.
    let name: String
    /// The variable its value is passed under: the `as` alias, or the last part of the name.
    let alias: String
    /// The value of `with` or `for`, or for `include` without one, the variable named like the partial.
    let value: LiquidValue
    /// `with value` or `for collection`, as the tag wrote it.
    let binding: PartialBinding?
    /// The keyword arguments, evaluated in the caller's scope.
    let arguments: [(String, LiquidValue)]
    /// The elements `render … for` renders the partial once for, or `nil` to render it once.
    let elements: LoopSegment?
    /// The points binding its scope scores each time the partial renders: a point for each argument, and the text
    /// of each name bound, the alias included, which is hashed to bind it.
    let scopeCost: Int
}
