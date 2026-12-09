import Liquid

final class AuthorDrop: LiquidDrop {
    let name: String
    let postCount: Int

    init(name: String, postCount: Int) {
        self.name = name
        self.postCount = postCount
    }

    func value(for key: String) -> LiquidValue? {
        switch key {
        case "name": .string(name)
        case "post_count": .int(postCount)
        default: nil
        }
    }
}
