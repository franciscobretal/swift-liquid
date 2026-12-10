import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// The standard filters called by the renderer: arguments evaluated from the template, errors located where the
/// filter is written, and the render's moment, UTC offset and limits in their context.
@Suite("Filters in a render")
struct FilterRenderingTests {
    @Test func filtersChainWithEvaluatedArguments() throws {
        let globals: [String: LiquidValue] = ["product": ["title": "Hat", "price": 1250, "tags": ["b", "a"]]]
        #expect(try Rendering.render("{{ product.title | upcase | append: '!' }}", globals) == "HAT!")
        #expect(try Rendering.render("{{ product.price | divided_by: 100.0 | round: 1 }}", globals) == "12.5")
        #expect(try Rendering.render("{{ product.tags | sort | join: ', ' }}", globals) == "a, b")
        #expect(try Rendering.render("{{ product | map: 'title' }}", globals) == "Hat")
        #expect(try Rendering.render("{% assign n = 'a,b,c' | split: ',' %}{{ n.size }}{{ n | last }}") == "3c")
        #expect(
            try Rendering.render(
                "{{ x | default: 'none', allow_false: true }}{{ f | default: 1, allow_false: true }}", ["f": false])
                == "nonefalse")
    }

    @Test func filterErrorsAreLocatedAtTheFilter() throws {
        let arity = try #require(Rendering.error("<p>\n  {{ 'a' | append }}</p>"))
        #expect(arity.kind == .argument)
        #expect(arity.message == "wrong number of arguments (given 1, expected 2)")
        #expect(arity.location?.line == 2)
        #expect(arity.location?.column == 12)
        let zero = try #require(Rendering.error("{{ 1 | plus: 1 | divided_by: n }}", ["n": 0]))
        #expect(zero.kind == .render)
        #expect(zero.message == "divided by 0")
        #expect(zero.location?.column == 18)
        let integer = Rendering.error("{{ 'hat' | slice: 'two' }}")
        #expect(integer?.message == "invalid integer")
        #expect("\(integer.map(String.init(describing:)) ?? "")".contains("test:1:"))
    }

    @Test func datesReadTheRendersMomentAndOffset() throws {
        let options = RenderOptions(now: 1_700_000_000, utcOffset: -5 * 3600)
        #expect(try Rendering.render("{{ 'now' | date: '%F %R %z' }}", options: options) == "2023-11-14 17:13 -0500")
        #expect(try Rendering.render("{{ 'today' | date: '%A' }}", options: options) == "Tuesday")
        #expect(try Rendering.render("{{ 0 | date: '%F %H' }}", options: options) == "1969-12-31 19")
        #expect(try Rendering.render("{{ '2016-03-14T10:15:00Z' | date: '%H:%M' }}", options: options) == "10:15")
        let utc = RenderOptions(now: 86_400)
        #expect(try Rendering.render("{{ 'now' | date: '%s %Z' }}", options: utc) == "86400 UTC")
    }

    @Test func aRenderWithoutAMomentUsesTheClock() throws {
        let before = Date().timeIntervalSince1970
        let template = try Environment().parse("{{ 'now' | date: '%s' }}")
        let seconds = try #require(Double(try template.render()))
        #expect(abs(seconds - before) < 60)
    }

    @Test func aFilterOverTheAssignLimitStopsTheRender() throws {
        let limits = LiquidLimits(maxAssignBytes: 64, maxRenderDuration: nil)
        let environment = Rendering.environment(limits: limits)
        let error = try #require(
            Rendering.error(
                "ok\n{{ 'x' | append: long | upcase }}", ["long": .string(String(repeating: "y", count: 64))],
                in: environment))
        #expect(error.kind == .limitExceeded(.assignBytes))
        #expect(error.location?.line == 2)
        #expect(Rendering.error("{{ (1..1000000000) | join }}", in: environment)?.kind == .limitExceeded(.assignBytes))
        #expect(try Rendering.render("{% assign a = 'a' | append: 'b' %}{{ a }}", in: environment) == "ab")
        let perRender = RenderOptions(limits: LiquidLimits(maxAssignBytes: 4, maxRenderDuration: nil), now: 0)
        #expect(Rendering.error("{{ 'abcde' | upcase }}", options: perRender)?.kind == .limitExceeded(.assignBytes))
    }

    @Test func filtersReadDrops() throws {
        let shelf: LiquidValue = .drop(AnyLiquidDrop(Shelf()))
        let globals: [String: LiquidValue] = ["shelf": shelf, "shelves": [shelf, shelf]]
        #expect(
            try Rendering.render("{{ shelf | size }}-{{ shelf | first }}-{{ shelf | join: '+' }}", globals)
                == "2-hat-hat+scarf")
        #expect(try Rendering.render("{{ shelves | map: 'name' | join }}", globals) == "shelf shelf")
        #expect(try Rendering.render("{{ shelves | where: 'name', 'shelf' | size }}", globals) == "2")
        #expect(try Rendering.render("{{ shelf | upcase }}{{ shelf.name | upcase }}", globals) == "SHELF")
    }

    @Test func filtersReadDecodedJSON() throws {
        let json =
            #"{"articles": [{"title": "B", "views": 3}, {"title": "a", "views": 12.5}, {"title": "C", "views": null}]}"#
        let data = try JSONDecoder().decode([String: LiquidValue].self, from: Data(json.utf8))
        #expect(try Rendering.render("{{ articles | sort_natural: 'title' | map: 'title' | join }}", data) == "a B C")
        #expect(try Rendering.render("{{ articles | sort: 'views' | map: 'title' | join }}", data) == "B a C")
        #expect(try Rendering.render("{{ articles | sum: 'views' }}", data) == "15.5")
        #expect(try Rendering.render("{{ articles | where: 'views' | size }}", data) == "2")
        #expect(try Rendering.render("{{ articles | find: 'title', 'C' | map: 'views' }}", data) == "")
    }
}

@Suite("Render options at their extremes")
struct ExtremeRenderOptionsTests {
    @Test func aUTCOffsetOfIntMinIsRejected() {
        let error = Rendering.error("{{ 0 | date: '%z' }}", options: RenderOptions(now: 0, utcOffset: .min))
        #expect(error?.kind == .argument)
    }
}
