import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering tablerow")
struct TablerowRenderingTests {
    @Test func rowsWrapAfterTheColumns() throws {
        let source = "{% tablerow i in (1..5) cols: 2 %}{{ i }}{% endtablerow %}"
        let expected = """
            <tr class="row1">
            <td class="col1">1</td><td class="col2">2</td></tr>
            <tr class="row2"><td class="col1">3</td><td class="col2">4</td></tr>
            <tr class="row3"><td class="col1">5</td></tr>

            """
        #expect(try Rendering.render(source) == expected)
    }

    @Test func withoutColumnsEveryCellIsOnOneRow() throws {
        let source = "{% tablerow i in (1..3) %}{{ tablerowloop.col }}{{ tablerowloop.row }}{% endtablerow %}"
        #expect(
            try Rendering.render(source)
                == "<tr class=\"row1\">\n<td class=\"col1\">11</td><td class=\"col2\">21</td><td class=\"col3\">31</td></tr>\n"
        )
    }

    @Test func tablerowloopObject() throws {
        let source = """
            {% tablerow i in (1..4) cols: 2 limit: 3 offset: 1 %}{{ tablerowloop.length }}{{ tablerowloop.index }}\
            {{ tablerowloop.index0 }}{{ tablerowloop.rindex }}{{ tablerowloop.rindex0 }}{{ tablerowloop.first }}\
            {{ tablerowloop.last }}{{ tablerowloop.col0 }}{{ tablerowloop.col_first }}{{ tablerowloop.col_last }}\
            {{ tablerowloop.name }}{{ forloop.index }}{% endtablerow %}
            """
        let output = try Rendering.render(source)
        #expect(output.contains(">31032truefalse0truefalse</td>"))
        #expect(output.contains(">32121falsefalse1falsetrue</td>"))
        #expect(output.contains(">33210falsetrue0truefalse</td>"))
        #expect(output.hasPrefix("<tr class=\"row1\">\n<td class=\"col1\">"))
    }

    @Test func emptyAndMissingCollections() throws {
        #expect(try Rendering.render("{% tablerow i in missing %}x{% endtablerow %}") == "")
        #expect(
            try Rendering.render("{% tablerow i in list %}x{% endtablerow %}", ["list": []])
                == "<tr class=\"row1\">\n</tr>\n")
        #expect(
            try Rendering.render("{% tablerow i in 'ab' %}{{ i }}{% endtablerow %}")
                == "<tr class=\"row1\">\n<td class=\"col1\">ab</td></tr>\n")
    }

    @Test func breakEndsTheTableAndContinueEndsTheCell() throws {
        let breaking = "{% tablerow i in (1..4) cols: 2 %}{{ i }}{% if i == 2 %}{% break %}{% endif %}{% endtablerow %}"
        #expect(
            try Rendering.render(breaking)
                == "<tr class=\"row1\">\n<td class=\"col1\">1</td><td class=\"col2\">2</td></tr>\n")
        let continuing = "{% tablerow i in (1..2) %}{% continue %}{{ i }}{% endtablerow %}"
        #expect(
            try Rendering.render(continuing)
                == "<tr class=\"row1\">\n<td class=\"col1\"></td><td class=\"col2\"></td></tr>\n")
    }

    @Test func zeroOrNegativeColumnsNeverWrap() throws {
        let source = "{% tablerow i in (1..2) cols: 0 %}{{ tablerowloop.col_last }}{% endtablerow %}"
        #expect(
            try Rendering.render(source)
                == "<tr class=\"row1\">\n<td class=\"col1\">false</td><td class=\"col2\">false</td></tr>\n")
    }

    @Test func invalidAttributesFail() {
        #expect(Rendering.error("{% tablerow i in (1..2) cols: 'x' %}{% endtablerow %}")?.message == "invalid integer")
        #expect(
            Rendering.error("{% tablerow i in (1..2) offset: nil %}{% endtablerow %}")?.message == "invalid integer")
        let overflow = Rendering.error(
            "{% tablerow i in (1..2) offset: n limit: n %}{% endtablerow %}", ["n": .int(Int.max)])
        #expect(overflow?.message == "The table's offset and limit overflow")
    }
}
