import Foundation
import Liquid

/// Calls a standard filter with inputs and arguments built from the input, and checks what the documentation
/// promises of filters.
///
/// - A filter never traps, and throws only a `LiquidError`.
/// - Calling a filter twice with the same values gives the same result, or the same error.
/// - A value a filter builds is no larger than ``LiquidLimits/maxAssignBytes``, unless it is one of the values the
///   filter was given, or of a size no input sets, such as the one character `first` takes from a string: up to
///   ``constantSize`` bytes. A template checks those against the limit as the filter returns them.
/// - The same call made from a template, where its work is scored, renders within the output limit, and takes no
///   more CPU time than ``WorkTime/bound(score:)`` allows its render score.
///
/// One input in eight uses ``FuzzLimits/defaults``, the rest tight limits.
public enum FilterHarness {
    /// The standard filters' names, in a fixed order.
    static let names = environment.filters.keys.sorted()

    /// The largest value a filter may build whatever its limit: one whose size its input does not set.
    static let constantSize = 16

    /// The environment whose filters are called.
    static let environment = Environment()

    /// Runs one input.
    public static func run(_ bytes: [UInt8]) {
        var input = FuzzInput(bytes)
        let name = names[input.word() % names.count]
        let limits = FuzzLimits.chosen(&input)
        let context = FilterContext(
            limits: limits, now: input.pick([0, 1_700_000_000.25, -1e9, .nan, 1e20, -.infinity]),
            utcOffset: input.pick([0, 3_600, -34_200, RenderOptions.maxUTCOffset]))
        var values = GeneratedValues(input.rest())
        let value = values.next()
        let arguments = (0..<values.count(upTo: 3)).map { _ in values.next() }
        let keyword: LiquidObject = values.count(upTo: 4) == 0 ? ["allow_false": values.next()] : [:]
        let call = FilterCall(name: name, input: value, arguments: arguments, keyword: keyword)
        Triage.show("\(call.source) with \(call.globals.mapValues(Triage.summary)) and \(limits)")
        let outcome = call.apply(context)
        Invariant.check(!differ(outcome, call.apply(context)), "\(name) differs the second time")
        if let result = outcome.result {
            let given = LiquidValue.array([value] + arguments + [.object(keyword)])
            Invariant.check(
                GeneratedValues.cost(of: result) <= max(limits.maxAssignBytes, constantSize)
                    || GeneratedValues.contains(given, result) == .same,
                "\(name) built \(GeneratedValues.cost(of: result)) bytes, past \(limits.maxAssignBytes)")
        }
        checkInTemplate(call, limits)
    }

    /// Whether two outcomes are known to differ, counting NaN as equal to itself: values too large to compare
    /// within ``GeneratedValues/maxComparisons`` are not known to differ.
    private static func differ(_ first: Outcome<LiquidValue>, _ second: Outcome<LiquidValue>) -> Bool {
        switch (first, second) {
        case (.finished(let left), .finished(let right)): GeneratedValues.compare(left, right) == .different
        case (.failed(let left), .failed(let right)): left != right
        default: true
        }
    }

    /// Makes the call from a template, where the filter's work is scored, and checks the render stays within its
    /// output limit and within the time its score allows.
    private static func checkInTemplate(_ call: FilterCall, _ limits: LiquidLimits) {
        let environment = Environment(limits: limits, syntax: .lax)
        var outcome: Outcome<String>?
        let seconds = WorkTime.measure {
            outcome = Outcome {
                try environment.parse(call.source).render(call.globals, options: RenderOptions(now: 0))
            }
        }
        if let output = outcome?.result {
            Invariant.check(output.utf8.count <= limits.maxOutputBytes, "\(call.name) wrote past the output limit")
        }
        let bound = WorkTime.bound(score: limits.maxRenderScore)
        Invariant.check(seconds <= bound, "\(call.name) took \(seconds) s of CPU, past \(bound) s for its score")
    }
}
