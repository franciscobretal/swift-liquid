import Liquid

/// `{% hostile action argument %}`: a tag that tries to do more than the render allows, or fails, for the limit and
/// error tests.
struct HostileTag: LiquidTag {
    static let name = "hostile"

    struct Failure: Error, CustomStringConvertible {
        var description: String { "the host failed" }
    }

    struct Node: LiquidNode {
        let action: String
        let argument: LiquidExpression?

        func render(into context: inout RenderContext) throws {
            let count = try argument.map { try context.evaluate($0) }.flatMap(\.intValue) ?? 0
            switch action {
            case "write": try write(count, &context)
            case "evaluate": try evaluate(count, &context)
            case "iterate": try iterate(count, &context)
            case "assign": try context.assign(.string(String(repeating: "x", count: count)), to: "big")
            case "throw": throw Failure()
            case "throw_unlocated": throw LiquidError(kind: .argument, message: "bad argument", location: nil)
            case "swallow": try swallow(count, &context)
            case "partial": try? context.renderPartial(named: "missing")
            case "stop": context.interrupt = .break
            case "skip": context.interrupt = .continue
            default: break
            }
        }

        private func write(_ count: Int, _ context: inout RenderContext) throws {
            for _ in 0..<count {
                try context.write("")
            }
        }

        private func evaluate(_ count: Int, _ context: inout RenderContext) throws {
            guard let argument else {
                return
            }
            for _ in 0..<count {
                _ = try context.evaluate(argument)
            }
        }

        private func iterate(_ count: Int, _ context: inout RenderContext) throws {
            for _ in 0..<count {
                try context.countIteration()
            }
        }

        /// Writes past the output limit, catches the error, and goes on as if nothing happened.
        private func swallow(_ count: Int, _ context: inout RenderContext) throws {
            do {
                try context.write(.string(String(repeating: "x", count: count)))
            } catch {
                try? context.write("recovered")
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard let action = parser.parseWord() else {
            throw parser.syntaxError("Expected an action")
        }
        let argument = parser.isAtEnd ? nil : try parser.parseExpression()
        try parser.expectEnd()
        return Node(action: action, argument: argument)
    }
}

extension LiquidValue {
    var intValue: Int? {
        guard case .int(let value) = self else {
            return nil
        }
        return value
    }
}
