import Liquid
import LiquidTestSupport
import Testing

/// A tag that reads what filters see of the render.
private struct NowTag: LiquidTag {
    static let name = "now"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            let filters = context.filterContext
            let locale = filters.registers["locale"] as? String ?? "none"
            try context.write(
                .string("\(Int(filters.now)) \(filters.utcOffset) \(locale) \(filters.limits.maxOutputBytes)"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node()
    }
}

/// `{% stubborn %}…{% endstubborn %}`: renders and captures its body, ignoring every error, then writes on.
private struct StubbornBlock: LiquidBlock {
    static let name = "stubborn"

    struct Node: LiquidNode {
        let captureFirst: Bool
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            if captureFirst {
                _ = try? context.capture(body)
            }
            try? context.render(body)
            _ = try? context.capture(body)
            try? context.write("after")
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(captureFirst: parser.consume("capture"), body: parser.body)
    }
}

/// `{% preface %}…{% endpreface %}`: renders its body once, then loops over it three times with `renderIteration`.
private struct PrefaceBlock: LiquidBlock {
    static let name = "preface"

    struct Node: LiquidNode {
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            try context.render(body)
            for _ in 1...3 {
                guard try context.renderIteration(body) else { break }
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(body: parser.body)
    }
}

@Suite("Render context")
struct RenderContextTests {
    @Test func writtenValuesAreEscapedUnlessSafe() throws {
        let html = try ExtensionTesting.environment(escaping: .html)
        #expect(try ExtensionTesting.render("{% loud t %}", ["t": "<b>"], in: html) == "&lt;B&gt;")
        #expect(try ExtensionTesting.render("{% loud t %}", ["t": "<b>"]) == "<B>")
    }

    @Test func assignmentsReachTheRestOfTheTemplate() throws {
        let source = "{% for i in (1..2) %}{% set last = i | times: 10 %}{% endfor %}{{ last }}"
        #expect(try ExtensionTesting.render(source) == "20")
    }

    @Test func undefinedVariablesFollowTheEnvironment() throws {
        let strict = try ExtensionTesting.environment(undefined: .strict)
        let error = thrownLiquidError { try ExtensionTesting.render("{% loud missing %}", in: strict) }
        #expect(error?.kind == .undefinedVariable)
        #expect(error?.location?.column == 1)
    }

    @Test func registersComeFromTheOptionsAndLastTheRender() throws {
        let options = RenderOptions(registers: ["tally_start": 10])
        #expect(try ExtensionTesting.render("{% tally %}{% tally %}", options: options) == "1112")
        #expect(try ExtensionTesting.render("{% tally %}{% tally %}") == "12")
    }

    @Test func renderPartialsReadTheCallersRegistersAndKeepTheirOwnChanges() throws {
        let environment = try ExtensionTesting.environment(partials: ["count": "{% tally %}{% tally %}"])
        let source = "{% tally %}{% render 'count' %}{% tally %}{% include 'count' %}{% tally %}"
        #expect(try ExtensionTesting.render(source, in: environment) == "1232345")
    }

    @Test func nodesSeeWhatFiltersSee() throws {
        let environment = try Environment(tags: [NowTag.self])
        let options = RenderOptions(
            limits: LiquidLimits(maxOutputBytes: 99, maxRenderDuration: nil), now: 1_000, utcOffset: 60,
            registers: ["locale": "fr"])
        #expect(try environment.parse("{% now %}").render(options: options) == "1000 60 fr 99")
        #expect(try environment.parse("{% now %}").render(options: RenderOptions(now: 5)).hasPrefix("5 0 none"))
    }

    @Test func filtersReadTheHostsRegisters() throws {
        let greet = Filter(name: "greet") { input, _, context in
            .string("\(context.registers["greeting"] as? String ?? "Hello"), \(input.text)")
        }
        let template = try Environment(filters: [greet]).parse("{{ 'Ada' | greet }}")
        #expect(try template.render(options: RenderOptions(registers: ["greeting": "Hi"])) == "Hi, Ada")
        #expect(try template.render() == "Hello, Ada")
        #expect(FilterContext().registers.isEmpty)
    }

    @Test func errorsAreLocatedAtTheTag() throws {
        let foreign = try #require(thrownLiquidError { try ExtensionTesting.render("ab\n {% hostile throw %}") })
        #expect(foreign.kind == .render)
        #expect(foreign.message == "the host failed")
        #expect(foreign.location?.line == 2)
        #expect(foreign.location?.column == 2)
        let unlocated = thrownLiquidError { try ExtensionTesting.render("{{ 1 }}{% hostile throw_unlocated %}") }
        #expect(unlocated?.kind == .argument)
        #expect(unlocated?.location?.column == 8)
    }

    @Test func errorsInABodyKeepTheirOwnLocation() throws {
        let source = "{% repeat 1 %}\n{{ 1 | divided_by: 0 }}{% endrepeat %}"
        let error = thrownLiquidError { try ExtensionTesting.render(source) }
        #expect(error?.location?.line == 2)
        #expect(error?.location?.column == 8)
    }

    @Test func aCaughtErrorStillFailsTheRender() throws {
        let environment = try ExtensionTesting.environment(
            limits: LiquidLimits(maxOutputBytes: 50, maxRenderDuration: nil))
        let error = thrownLiquidError { try ExtensionTesting.render("{% hostile swallow 100 %}", in: environment) }
        #expect(error?.kind == .limitExceeded(.outputBytes))
        #expect(
            try ExtensionTesting.render("{% hostile swallow 10 %}", in: environment)
                == String(repeating: "x", count: 10))
    }

    @Test func everyOperationAfterAFailureFailsAgain() throws {
        let environment = try Environment(outputEscaping: .none, tags: [StubbornBlock.self])
        for source in [
            "{% stubborn %}{{ 1 | divided_by: 0 }}{% endstubborn %}",
            "{% stubborn capture %}{{ x | divided_by: 0 }}{% endstubborn %}",
        ] {
            let error = thrownLiquidError { try environment.parse(source).render(["x": 1]) }
            #expect(error?.message == "divided by 0")
        }
        #expect(try environment.parse("{% stubborn capture %}a{% endstubborn %}").render() == "aafter")
    }

    @Test func noBodyRendersOnceInterrupted() throws {
        let environment = try Environment(outputEscaping: .none, tags: [StubbornBlock.self, OnlyIfBlock.self])
        let captured = "{% for i in (1..2) %}{% stubborn capture %}{{ i }}{% break %}{% endstubborn %}{% endfor %}"
        #expect(try environment.parse(captured).render() == "after")
        let rendered = """
            {% for i in (1..2) %}{% only_if false %}{% otherwise %}{{ i }}{% break %}\
            {% otherwise %}never{% endonly_if %}{% endfor %}
            """
        #expect(try environment.parse(rendered).render() == "1")
    }

    @Test func breakInAnIterationEndsTheNodesLoopOnly() throws {
        let source =
            "{% for i in (1..3) %}[{% repeat 3 %}{{ index }}{% if index == 2 %}{% break %}{% endif %}"
            + "{% endrepeat %}]{% endfor %}"
        #expect(try ExtensionTesting.render(source) == "[12][12][12]")
    }

    @Test func continueInAnIterationEndsThatIterationOnly() throws {
        let source = "{% repeat 3 %}{% if index == 2 %}{% continue %}{% endif %}{{ index }}{% endrepeat %}"
        #expect(try ExtensionTesting.render(source) == "13")
        let nested = "{% for i in (1..2) %}{% repeat 2 %}{% continue %}x{% endrepeat %}{{ i }}{% endfor %}"
        #expect(try ExtensionTesting.render(nested) == "12")
    }

    @Test func anInterruptFromOutsideTheLoopIsLeftForTheEnclosingLoop() throws {
        let environment = try Environment(outputEscaping: .none, tags: [PrefaceBlock.self])
        let source = "{% for i in (1..3) %}{{ i }}{% preface %}{% break %}{% endpreface %}{% endfor %}"
        #expect(try environment.parse(source).render() == "1")
        let skipped = "{% for i in (1..3) %}{% preface %}{{ i }}{% continue %}{% endpreface %}!{% endfor %}"
        #expect(try environment.parse(skipped).render() == "123")
        #expect(try environment.parse("{% preface %}x{% endpreface %}").render() == "xxxx")
    }

    @Test func eachIterationCountsAgainstTheLoopLimit() throws {
        let environment = try Environment(
            limits: LiquidLimits(maxLoopIterations: 3, maxRenderDuration: nil), tags: [PrefaceBlock.self])
        #expect(try environment.parse("{% preface %}x{% endpreface %}").render() == "xxxx")
        let limited = try Environment(
            limits: LiquidLimits(maxLoopIterations: 2, maxRenderDuration: nil), tags: [PrefaceBlock.self])
        let error = thrownLiquidError { try limited.parse("{% preface %}x{% endpreface %}").render() }
        #expect(error?.kind == .limitExceeded(.loopIterations))
    }

    @Test func oneTemplateRendersFromManyTasks() async throws {
        let template = try ExtensionTesting.environment().parse(
            "{% repeat n %}{% tally %}{% loud index %}{% endrepeat %}")
        let outputs = try await withThrowingTaskGroup(of: (Int, String).self) { group in
            for n in 1...24 {
                group.addTask { (n, try template.render(["n": .int(n)])) }
            }
            return try await group.reduce(into: [Int: String]()) { $0[$1.0] = $1.1 }
        }
        for (n, output) in outputs {
            #expect(output == (1...n).map { "\($0)\($0)" }.joined())
        }
    }
}
