/// The vocabulary the catalog is built from. Some words carry `&`, `<`, `>` and quotes, so escaping has work to do.
enum Words {
    static let adjectives = [
        "Classic", "Rugged", "Lightweight", "Men's", "Women's", "Everyday", "Packable", "Waterproof", "Insulated",
        "Vintage", "Heavy-Duty", "Slim",
    ]
    static let materials = [
        "Cotton & Linen", "Merino", "Canvas", "Leather", "Nylon", "Down", "Fleece", "Recycled <Poly>", "Wool", "Hemp",
    ]
    static let nouns = [
        "Shirt", "Jacket", "Backpack", "Duffel", "Beanie", "Socks", "Parka", "Tote", "Vest", "Hoodie", "Trousers",
        "\"Explorer\" Cap",
    ]
    static let vendors = [
        "Example Vendor 1", "Example Vendor 2 & Co", "Example Vendor 3", "Example Vendor 4 & Co", "Example Vendor 5",
    ]
    static let tags = [
        "new", "sale", "outdoor", "travel", "winter", "summer", "organic", "bestseller", "limited", "gift",
    ]
    static let sizes = ["XS", "S", "M", "L", "XL"]
    static let colors = ["Red", "Navy", "Olive", "Black", "Sand", "Rust"]
    static let sentences = [
        "Built for long days on the trail & short nights in town.",
        "Made from fibres that keep you warm when it's < 5 °C.",
        "A \"go-anywhere\" piece that packs down small.",
        "Reinforced seams & a relaxed fit for layering.",
        "Dries fast, resists odour, and looks good doing it.",
        "Our customers' favourite for three seasons running.",
    ]
}
