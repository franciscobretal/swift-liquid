import Liquid
import Testing

private final class ArticleDrop: LiquidDrop {
    let title: String

    init(title: String) {
        self.title = title
    }

    func value(for key: String) -> LiquidValue? {
        key == "title" ? .string(title) : nil
    }
}

private final class ListDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }
    var liquidSize: Int? { 2 }
    var liquidElements: [LiquidValue]? { [1, 2] }
    func toLiquid() -> LiquidValue? { "list" }
}

@Suite("AnyLiquidDrop")
struct AnyLiquidDropTests {
    @Test func equalityIsIdentity() {
        let drop = ArticleDrop(title: "a")
        #expect(AnyLiquidDrop(drop) == AnyLiquidDrop(drop))
        #expect(AnyLiquidDrop(drop) != AnyLiquidDrop(ArticleDrop(title: "a")))
        #expect(Set([LiquidValue.drop(AnyLiquidDrop(drop)), .drop(AnyLiquidDrop(drop))]).count == 1)
    }

    @Test func defaultsAreNil() {
        let drop = ArticleDrop(title: "Hello")
        #expect(drop.value(for: "title") == "Hello")
        #expect(drop.value(for: "body") == nil)
        #expect(drop.liquidSize == nil)
        #expect(drop.liquidElements == nil)
        #expect(drop.toLiquid() == nil)
    }

    @Test func requirementsCanBeOverridden() {
        let box = AnyLiquidDrop(ListDrop())
        #expect(box.base.liquidSize == 2)
        #expect(box.base.liquidElements == [1, 2])
        #expect(box.base.toLiquid() == "list")
        #expect(box.base.value(for: "x") == nil)
        #expect(LiquidValue.drop(box).isTruthy)
    }
}
