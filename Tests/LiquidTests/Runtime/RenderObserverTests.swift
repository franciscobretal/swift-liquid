import Liquid
import LiquidTestSupport
import Testing

@Suite("Render observer")
struct RenderObserverTests {
    /// Records what the render tells it, in order.
    final class Recorder: RenderObserver, @unchecked Sendable {
        private(set) var events: [String] = []

        func willRenderPartial(named name: String) {
            events.append("+\(name)")
        }

        func didRenderPartial(named name: String) {
            events.append("-\(name)")
        }
    }

    private static let partials = [
        "card": "<li>{{ title }}{% render 'badge' %}</li>",
        "badge": "*",
        "row": "{{ row }}",
        "broken": "{% render 'badge' %}{{ 1 | divided_by: 0 }}",
        "endless": "{% render 'endless' %}",
    ]

    private func observed(
        _ source: String, _ globals: [String: LiquidValue] = [:], limits: LiquidLimits = .untimed,
        allowsInclude: Bool = true
    ) throws -> (String, [String]) {
        let recorder = Recorder()
        let environment = Rendering.environment(limits: limits, partials: Self.partials, allowsInclude: allowsInclude)
        let output = try Rendering.render(
            source, globals, in: environment, options: RenderOptions(now: 0, observer: recorder))
        return (output, recorder.events)
    }

    @Test func enteringAndLeavingNestAsThePartialsDo() throws {
        let (output, events) = try observed("{% render 'card', title: 'A' %}{% render 'badge' %}")
        #expect(output == "<li>A*</li>*")
        #expect(events == ["+card", "+badge", "-badge", "-card", "+badge", "-badge"])
    }

    @Test func renderForEntersOncePerElement() throws {
        let (output, events) = try observed("{% render 'row' for rows as row %}", ["rows": [1, 2]])
        #expect(output == "12")
        #expect(events == ["+row", "-row", "+row", "-row"])
    }

    @Test func includeIsObservedToo() throws {
        let (output, events) = try observed("{% include 'row' with 7 %}")
        #expect(output == "7")
        #expect(events == ["+row", "-row"])
    }

    @Test func aPartialACustomTagRendersIsObserved() throws {
        let recorder = Recorder()
        let environment = try ExtensionTesting.environment(partials: ["frame": "[{{ content }}]"])
        let output = try ExtensionTesting.render(
            "{% layout 'frame' %}x{% endlayout %}", in: environment, options: RenderOptions(observer: recorder))
        #expect(output == "[x]")
        #expect(recorder.events == ["+frame", "-frame"])
    }

    @Test func aPartialThatThrowsIsStillLeft() throws {
        let recorder = Recorder()
        let environment = Rendering.environment(partials: Self.partials)
        let error = Rendering.error(
            "{% render 'card', title: 'A' %}{% render 'broken' %}", in: environment,
            options: RenderOptions(observer: recorder))
        #expect(error != nil)
        #expect(recorder.events == ["+card", "+badge", "-badge", "-card", "+broken", "+badge", "-badge", "-broken"])
    }

    @Test func everyEnteredPartialIsLeftWhenTheDepthLimitStopsTheRender() throws {
        let recorder = Recorder()
        var limits = LiquidLimits.untimed
        limits.maxPartialDepth = 3
        let environment = Rendering.environment(limits: limits, partials: Self.partials)
        let error = Rendering.error(
            "{% render 'endless' %}", in: environment, options: RenderOptions(observer: recorder))
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(recorder.events == ["+endless", "+endless", "+endless", "-endless", "-endless", "-endless"])
    }

    @Test func aMissingPartialIsNeitherEnteredNorLeft() throws {
        let recorder = Recorder()
        let environment = Rendering.environment(partials: Self.partials)
        let error = Rendering.error(
            "{% render 'absent' %}", in: environment, options: RenderOptions(observer: recorder))
        #expect(error?.kind == .render)
        #expect(recorder.events.isEmpty)
    }

    @Test func theNameIsTheTemplatesName() throws {
        struct Renamed: PartialSource {
            let template: Template

            func partial(named name: String) throws -> PartialContent? {
                .template(template)
            }
        }
        let recorder = Recorder()
        let card = try Environment().parse("card", name: "components/card")
        let environment = Environment(partials: Renamed(template: card))
        let output = try environment.parse("{% render 'card' %}").render(
            [:], options: RenderOptions(observer: recorder))
        #expect(output == "card")
        #expect(recorder.events == ["+components/card", "-components/card"])
    }

    @Test func aRenderWithoutAnObserverRendersTheSame() throws {
        let source = "{% render 'card', title: 'A' %}{% render 'row' for rows as row %}"
        let environment = Rendering.environment(partials: Self.partials)
        let plain = try Rendering.render(source, ["rows": [1, 2]], in: environment)
        let (observedOutput, _) = try observed(source, ["rows": [1, 2]])
        #expect(plain == observedOutput)
    }
}
