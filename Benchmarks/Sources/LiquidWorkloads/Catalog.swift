/// The data every workload renders: a collection of products with variants, a user, a page, an article and a deeply
/// nested settings object. Built from a fixed seed, so it is the same on every run and every platform.
public enum Catalog {
    /// The number of products in the collection.
    public static let productCount = 1_000

    /// The data as a JSON document, the form a host typically receives it in.
    public static let json: String = document(productCount: productCount).text

    /// The data as a JSON document with `productCount` products.
    ///
    /// - Parameter productCount: How many products the collection holds.
    /// - Returns: The document.
    public static func document(productCount: Int) -> JSONValue {
        var generator = SeededGenerator(seed: 0x51F7_11C0)
        let products = (0..<productCount).map { product(number: $0, generator: &generator) }
        return .object([
            ("collection", collection(products)),
            ("settings", settings),
            ("user", user),
            ("page", page),
            ("article", article),
            ("menu", menu),
            ("levels", .array((1...12).map(JSONValue.int))),
        ])
    }

    private static func collection(_ products: [JSONValue]) -> JSONValue {
        .object([
            ("title", .string("Outdoor & Travel <New>")),
            ("handle", .string("outdoor-travel")),
            ("description", .string("<p>Gear for the \"long weekend\" & beyond.</p>")),
            ("products", .array(products)),
        ])
    }

    private static func product(number: Int, generator: inout SeededGenerator) -> JSONValue {
        let title =
            "\(generator.pick(Words.adjectives)) \(generator.pick(Words.materials)) \(generator.pick(Words.nouns))"
        let price = generator.int(in: 500...50_000)
        let onSale = generator.int(in: 0...3) == 0
        let variantCount = generator.int(in: 3...5)
        return .object([
            ("id", .int(number + 1)),
            ("title", .string(title)),
            ("handle", .string("product-\(number + 1)")),
            ("vendor", .string(generator.pick(Words.vendors))),
            ("price", .int(price)),
            ("compare_at_price", onSale ? .int(price + price / 5) : .null),
            ("available", .bool(generator.int(in: 0...9) != 0)),
            ("weight", .double(Double(generator.int(in: 50...5_000)) / 7)),
            ("tags", .array((0..<generator.int(in: 3...5)).map { _ in .string(generator.pick(Words.tags)) })),
            ("created_at", .string(timestamp(generator: &generator))),
            ("updated_at", .int(1_700_000_000 + generator.int(in: 0...60_000_000))),
            ("description", .string(description(title: title, generator: &generator))),
            ("variants", .array((0..<variantCount).map { variant(number: $0, price: price, generator: &generator) })),
            ("metadata", metadata(generator: &generator)),
        ])
    }

    private static func variant(number: Int, price: Int, generator: inout SeededGenerator) -> JSONValue {
        let size = generator.pick(Words.sizes)
        let color = generator.pick(Words.colors)
        return .object([
            ("id", .int(number + 1)),
            ("title", .string("\(size) / \(color)")),
            ("sku", .string("SKU-\(generator.int(in: 10_000...99_999))")),
            ("price", .int(price + number * 250)),
            ("available", .bool(generator.int(in: 0...4) != 0)),
            ("inventory_quantity", .int(generator.int(in: 0...120))),
            ("options", .object([("size", .string(size)), ("color", .string(color))])),
        ])
    }

    private static func metadata(generator: inout SeededGenerator) -> JSONValue {
        let outer = JSONValue.object([
            ("width", .int(generator.int(in: 10...90))),
            ("height", .int(generator.int(in: 10...90))),
            ("depth", .int(generator.int(in: 10...90))),
        ])
        return .object([("dimensions", .object([("box", .object([("outer", outer)]))]))])
    }

    private static func timestamp(generator: inout SeededGenerator) -> String {
        let month = generator.int(in: 1...12)
        let day = generator.int(in: 1...28)
        let hour = generator.int(in: 0...23)
        let minute = generator.int(in: 0...59)
        return "2025-\(twoDigits(month))-\(twoDigits(day)) \(twoDigits(hour)):\(twoDigits(minute)):00"
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : String(value)
    }

    private static func description(title: String, generator: inout SeededGenerator) -> String {
        let sentences = (0..<3).map { _ in generator.pick(Words.sentences) }
        return
            "<p><strong>\(title)</strong>: \(sentences.joined(separator: " "))</p>\n<p>Care: \"wash cold\" & dry flat.</p>"
    }

    private static let settings: JSONValue = {
        var level = JSONValue.object([("hex", .string("#1a2b3c")), ("name", .string("Deep <Sea> & Sky"))])
        for key in ["dark", "shades", "primary", "palette", "colors", "theme"] {
            level = .object([(key, level)])
        }
        guard case .object(let theme) = level else {
            return level
        }
        return .object(theme + [("currency", .string("EUR")), ("date_format", .string("%d %b %Y"))])
    }()

    private static let user: JSONValue = .object([
        ("name", .string("Jane \"admin\" <Doe>")),
        ("email", .string("jane.doe@example.com")),
        (
            "account",
            .object([
                (
                    "profile",
                    .object([("address", .object([("city", .string("Zürich & Bern")), ("zip", .int(8_001))]))])
                )
            ])
        ),
    ])

    private static let page: JSONValue = .object([
        ("title", .string("Spring \"Sale\" & Clearance <2026>")),
        ("url", .string("/pages/spring-sale?ref=home&utm=1")),
    ])

    private static let article: JSONValue = .object([
        ("title", .string("Ten <tips> for packing light & smart")),
        ("author", .string("Sample Author & Co")),
        (
            "excerpt",
            .string(
                "Pack \"less\" & carry more: roll, don't fold <always>; keep liquids < 100 ml & 'travel-size' "
                    + "bottles in one bag; wear the heaviest shoes > 1 pair packed.")
        ),
    ])

    private static let menu: JSONValue = .array(
        ["Home", "New & Noteworthy", "Outdoor", "Travel", "Sale <50%>", "About \"us\""].enumerated().map {
            .object([("title", .string($0.element)), ("url", .string("/pages/\($0.offset)"))])
        })
}
