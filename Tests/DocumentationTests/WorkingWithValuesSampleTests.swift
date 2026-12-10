import Foundation
import Liquid
import Testing

/// The samples of the Working with Values article.
@Suite("Working with values samples")
struct WorkingWithValuesSampleTests {
    @Test func literals() {
        let globals: [String: LiquidValue] = [
            "page": [
                "title": "Installation",
                "sections": [
                    ["heading": "Requirements", "slug": "requirements"],
                    ["heading": "Adding the package", "slug": "adding-the-package"],
                ],
                "word_count": 640,
                "rating": 4.5,
                "published": true,
            ]
        ]
        guard case .object(let page)? = globals["page"] else {
            Issue.record("expected an object")
            return
        }
        #expect(page.keys == ["title", "sections", "word_count", "rating", "published"])
        #expect(page["rating"] == .double(4.5))
        #expect(page["word_count"] == .int(640))
    }

    @Test func objectsKeepTheirOrder() {
        var author: LiquidObject = ["name": "Ada", "role": "editor"]
        author["joined"] = 2021
        author["role"] = "author"

        // author.keys is ["name", "role", "joined"]
        #expect(author.keys == ["name", "role", "joined"])
        let reordered: LiquidObject = ["joined": 2021, "role": "author", "name": "Ada"]
        // author == reordered
        #expect(author == reordered)
        author["joined"] = nil
        #expect(author.keys == ["name", "role"])
    }

    @Test func ranges() {
        let pages = LiquidRange(1, 10)
        // pages.count is 10
        #expect(pages.count == 10)
        let backwards = LiquidRange(5, 1)
        // backwards.isEmpty is true, backwards.count is 0
        #expect(backwards.isEmpty)
        #expect(backwards.count == 0)
        #expect(LiquidRange(Int.min, Int.max).count == nil)
    }

    @Test func truthiness() {
        let zero: LiquidValue = 0
        let empty: LiquidValue = ""
        // zero.isTruthy and empty.isTruthy are both true
        // LiquidValue.null.isTruthy is false
        #expect(zero.isTruthy && empty.isTruthy)
        #expect(!LiquidValue.null.isTruthy)
        #expect(!LiquidValue.bool(false).isTruthy)
        #expect(LiquidValue.array([]).isTruthy)
    }

    @Test func drops() {
        let author = LiquidValue.drop(AnyLiquidDrop(AuthorDrop(name: "Ada", postCount: 12)))
        guard case .drop(let box) = author else {
            Issue.record("expected a drop")
            return
        }
        #expect(box.base.value(for: "name") == "Ada")
        #expect(box.base.value(for: "post_count") == 12)
        #expect(box.base.value(for: "email") == nil)
        #expect(box.base.liquidSize == nil)
        #expect(author == author)
        #expect(author != .drop(AnyLiquidDrop(AuthorDrop(name: "Ada", postCount: 12))))
    }

    @Test func readingJSONInOrder() throws {
        let product = try LiquidValue(json: #"{"title": "Shirt", "price": 1999, "sizes": ["S", "M"]}"#)
        let template = try Environment().parse("{% for pair in product %}{{ pair[0] }} {% endfor %}")
        let keys = try template.render(["product": product])
        // keys == "title price sizes "
        #expect(keys == "title price sizes ")
        #expect(product == ["title": "Shirt", "price": 1999, "sizes": ["S", "M"]])
    }

    @Test func readingJSONIntoGlobals() throws {
        let document = try LiquidValue(json: #"{"post": {"title": "Hello", "tags": ["swift", "liquid"]}}"#)
        var globals: [String: LiquidValue] = [:]
        if case .object(let variables) = document {
            for (name, value) in variables {
                globals[name] = value
            }
        }
        let html = try Environment().parse("{{ post.title }}: {{ post.tags | join: ', ' }}").render(globals)
        // html == "Hello: swift, liquid"
        #expect(html == "Hello: swift, liquid")
    }

    @Test func readingJSONErrors() {
        do throws(LiquidJSONError) {
            _ = try LiquidValue(json: #"{"title": "Shirt",}"#)
            Issue.record("expected a LiquidJSONError")
        } catch {
            print(error)
            #expect("\(error)" == "JSON syntax error at line 1, column 19 (byte 18): Expected a string key, found '}'")
            #expect(error.kind == .syntax)
            // JSON syntax error at line 1, column 19 (byte 18): Expected a string key, found '}'
            print(error.offset)
            #expect(error.offset == 18)
            // 18
        }
    }

    @Test func decodingJSON() throws {
        let json = Data(#"{"page": {"title": "Installation", "word_count": 640, "rating": 4.5}}"#.utf8)
        let data = try JSONDecoder().decode([String: LiquidValue].self, from: json)
        #expect(data["page"] == ["title": "Installation", "word_count": .int(640), "rating": .double(4.5)])
    }

    @Test func decodingDepthCap() throws {
        let decoder = JSONDecoder()
        decoder.userInfo.liquidMaxDecodingDepth = 16

        let deep = Data((String(repeating: "[", count: 20) + String(repeating: "]", count: 20)).utf8)
        do {
            _ = try decoder.decode(LiquidValue.self, from: deep)
            Issue.record("expected the depth cap")
        } catch DecodingError.dataCorrupted(let context) {
            print(context.debugDescription)
            #expect(context.debugDescription == "Arrays and objects are nested deeper than the limit of 16 levels")
            // Arrays and objects are nested deeper than the limit of 16 levels
        }
        #expect(LiquidValue.defaultMaxDecodingDepth == 128)
        let key = try #require(CodingUserInfoKey(rawValue: "swift-liquid.maxDecodingDepth"))
        #expect(decoder.userInfo[key] as? Int == 16)
    }
}
