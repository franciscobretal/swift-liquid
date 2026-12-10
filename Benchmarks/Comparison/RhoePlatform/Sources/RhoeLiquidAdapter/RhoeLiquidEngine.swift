import ComparisonSupport
import Foundation
import LiquidCore
import LiquidLexer
import LiquidParser
import LiquidWorkloads
import RhoeLiquid

/// RhoeLiquid (github.com/RhoePlatform/RhoeLiquid), Apache-2.0.
public struct RhoeLiquidEngine: ComparedEngine {
    /// The name its benchmarks are recorded under.
    public static let name = "rhoeliquid"

    private let engine: LiquidEngine
    // The engine takes its context as `[String: Any]`, which is not `Sendable`; it is built once and only read.
    nonisolated(unsafe) private let context: [String: Any]

    /// Reads the catalog with `JSONSerialization`, the form the engine takes data in.
    ///
    /// - Throws: An error when the catalog does not read as an object.
    public init() throws {
        engine = LiquidEngine()
        let json = try JSONSerialization.jsonObject(with: Data(Catalog.json.utf8))
        guard let object = Self.plain(json) as? [String: Any] else {
            throw ComparisonError.notAnObject
        }
        context = object
    }

    /// `JSONSerialization` gives numbers and booleans as `NSNumber`, which the engine prints as `1.0` and cannot
    /// compare with `nil`; a host would hand it Swift values, so they are converted.
    private static func plain(_ value: Any) -> Any {
        switch value {
        case let object as [String: Any]: return object.mapValues(plain)
        case let array as [Any]: return array.map(plain)
        case let number as NSNumber: return plain(number)
        default: return value
        }
    }

    private static func plain(_ number: NSNumber) -> Any {
        switch String(cString: number.objCType) {
        case "c", "B": return number.boolValue
        case "f", "d": return number.doubleValue
        default: return number.intValue
        }
    }

    /// The layout is not run: the engine reads partials only from files, again on every render.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: The reason for a workload with partials, otherwise `nil`.
    public static func unsupported(_ workload: Workload) -> String? {
        workload.partials.isEmpty ? nil : "reads partials only from files, on every render"
    }

    /// The template's source: the engine parses from it.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: Its source.
    public func source(for workload: Workload) -> String {
        workload.source
    }

    /// Lexes and parses the template.
    ///
    /// - Parameter source: The template's source.
    /// - Returns: The syntax tree.
    /// - Throws: The engine's lexer or parser error.
    public func parse(_ source: String) async throws -> ASTNode {
        try Parser(consuming: try Lexer(source).tokenize(), source: source).parse()
    }

    /// Renders the syntax tree with the catalog.
    ///
    /// - Parameter parsed: The syntax tree.
    /// - Returns: The output.
    /// - Throws: The engine's render error.
    public func render(_ parsed: ASTNode) async throws -> String {
        try await engine.render(ast: parsed, context: context)
    }
}
