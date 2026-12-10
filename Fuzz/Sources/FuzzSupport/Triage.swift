import Foundation
import Liquid

/// Shows what a harness runs when `FUZZ_VERBOSE` is set, to tell what a saved input does when it is replayed.
enum Triage {
    static let isVerbose = ProcessInfo.processInfo.environment["FUZZ_VERBOSE"] != nil

    static func show(_ text: @autoclosure () -> String) {
        if isVerbose {
            FileHandle.standardError.write(Data((text() + "\n").utf8))
        }
    }

    /// A short description of a value, which may hold a million elements.
    static func summary(_ value: LiquidValue) -> String {
        switch value {
        case .array(let elements): "array of \(elements.count), first \(elements.first.map(summary) ?? "-")"
        case .string(let text): "string of \(text.utf8.count) bytes: \(text.prefix(40).debugDescription)"
        case .safe(let text): "safe string of \(text.utf8.count) bytes: \(text.prefix(40).debugDescription)"
        case .object(let object): "object of \(object.count)"
        default: "\(value)".prefix(80).description
        }
    }
}
