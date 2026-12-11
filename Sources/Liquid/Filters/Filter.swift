/// A filter, as in `{{ value | name: argument }}`.
///
/// Filters are resolved when a template is parsed: the syntax tree holds the filter itself, so rendering never looks
/// one up by name. Add filters to an ``Environment``; one with a standard filter's name replaces it.
///
/// ```swift
/// let initials = Filter(name: "initials") { input, _ in
///     guard case .string(let name) = input else {
///         return input
///     }
///     return .string(String(name.split(separator: " ").compactMap(\.first)))
/// }
/// let environment = Environment(filters: [initials])
/// ```
///
/// A filter that depends on the render, one that builds values sized by its input or one that works with dates, takes
/// a third parameter, the ``FilterContext``:
///
/// ```swift
/// let secondsAgo = Filter(name: "seconds_ago") { input, _, context in
///     guard case .int(let timestamp) = input else {
///         return input
///     }
///     return .double(context.now - Double(timestamp))
/// }
/// ```
///
/// The renderer calls ``function`` with the value on the filter's left, its ``FilterArguments`` and the render's
/// ``FilterContext``.
public struct Filter: Sendable {
    /// The function a filter runs: the value on its left, its arguments and the render's context, returning the new
    /// value.
    public typealias Function =
        @Sendable (_ input: LiquidValue, _ arguments: FilterArguments, _ context: FilterContext) throws -> LiquidValue

    /// The function of a filter that does not read its ``FilterContext``.
    public typealias ContextFreeFunction =
        @Sendable (_ input: LiquidValue, _ arguments: FilterArguments) throws -> LiquidValue

    /// The name the filter is written with.
    public let name: String
    /// What the filter does.
    public let function: Function
    /// Whether this stands for a filter the environment does not define, kept in lax mode and returning its input.
    package let isUndefined: Bool

    /// The function of a filter that reports the work it does: it adds to `work` the bytes it reads, before it
    /// returns and before it throws, and the renderer charges them to the render's score.
    package typealias MeteredFunction =
        @Sendable (
            _ input: LiquidValue, _ arguments: FilterArguments, _ context: FilterContext, _ work: inout Int
        ) throws -> LiquidValue

    /// The metered function of a standard filter; `nil` for a host's filter, charged by what it returns alone.
    package let metered: MeteredFunction?
    /// Whether the filter is a standard filter that reads a property of the values it is given, as `map` and
    /// `where` do, and so may read a variable through `self`.
    let readsProperties: Bool

    /// Creates a filter that reads the render's ``FilterContext``.
    ///
    /// - Parameters:
    ///   - name: The name templates call the filter by, as in `{{ value | name }}`.
    ///   - function: What the filter does. It throws to fail the render.
    public init(name: String, function: @escaping Function) {
        self.init(name: name, isUndefined: false, function: function)
    }

    /// Creates a filter that does not read the render's ``FilterContext``.
    ///
    /// - Parameters:
    ///   - name: The name templates call the filter by, as in `{{ value | name }}`.
    ///   - function: What the filter does. It throws to fail the render.
    public init(name: String, function: @escaping ContextFreeFunction) {
        self.init(name: name, isUndefined: false) { input, arguments, _ in try function(input, arguments) }
    }

    /// Creates a filter that reports the work it does, for the standard filters. ``function`` runs it without the
    /// report.
    package init(name: String, readsProperties: Bool = false, metered: @escaping MeteredFunction) {
        self.name = name
        self.readsProperties = readsProperties
        self.function = { input, arguments, context in
            var work = 0
            return try metered(input, arguments, context, &work)
        }
        self.isUndefined = false
        self.metered = metered
    }

    private init(name: String, isUndefined: Bool, function: @escaping Function) {
        self.name = name
        self.function = function
        self.isUndefined = isUndefined
        self.metered = nil
        self.readsProperties = false
    }

    static func undefined(named name: String) -> Filter {
        Filter(name: name, isUndefined: true) { input, _, _ in input }
    }
}
