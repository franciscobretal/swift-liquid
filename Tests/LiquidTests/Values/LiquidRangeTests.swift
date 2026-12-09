import Liquid
import Testing

@Suite("LiquidRange")
struct LiquidRangeTests {
    @Test func countsInclusively() {
        #expect(LiquidRange(1, 5).count == 5)
        #expect(LiquidRange(-2, 2).count == 5)
        #expect(LiquidRange(3, 3).count == 1)
    }

    @Test func reversedBoundsAreEmpty() {
        #expect(LiquidRange(5, 1).isEmpty)
        #expect(LiquidRange(5, 1).count == 0)
        #expect(!LiquidRange(1, 5).isEmpty)
    }

    @Test func countThatOverflowsIsNil() {
        #expect(LiquidRange(Int.min, Int.max).count == nil)
        #expect(LiquidRange(0, Int.max).count == nil)
        #expect(LiquidRange(1, Int.max).count == Int.max)
    }
}
