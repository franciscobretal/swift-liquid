import Liquid

/// A user the template reads field by field; written on its own, it is the user's name.
final class UserDrop: LiquidDrop {
    let name: String
    let articles: [LiquidValue]

    init(name: String, articles: [LiquidValue] = []) {
        self.name = name
        self.articles = articles
    }

    func value(for key: String) -> LiquidValue? {
        switch key {
        case "name": .string(name)
        case "first_name": .string(name.split(separator: " ").first.map(String.init) ?? name)
        default: nil
        }
    }

    var liquidSize: Int? {
        articles.count
    }

    var liquidElements: [LiquidValue]? {
        articles
    }

    func toLiquid() -> LiquidValue? {
        .string(name)
    }
}
