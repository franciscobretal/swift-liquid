import Liquid
import Testing

@Suite("LiquidObject")
struct LiquidObjectTests {
    @Test func keepsInsertionOrder() {
        let object: LiquidObject = ["b": 1, "a": 2, "c": 3]
        #expect(object.keys == ["b", "a", "c"])
        #expect(object.values == [1, 2, 3])
        #expect(object.map(\.key) == ["b", "a", "c"])
    }

    @Test func repeatedKeysKeepFirstPositionAndLastValue() {
        let object = LiquidObject([("a", 1), ("b", 2), ("a", 3)])
        #expect(object.keys == ["a", "b"])
        #expect(object["a"] == 3)
    }

    @Test func updateReturnsTheOldValue() {
        var object = LiquidObject()
        #expect(object.isEmpty)
        #expect(object.updateValue(1, forKey: "a") == nil)
        #expect(object.updateValue(2, forKey: "a") == 1)
        #expect(object.count == 1)
    }

    @Test func assigningNilRemoves() {
        var object: LiquidObject = ["a": 1, "b": 2]
        object["a"] = nil
        #expect(object.keys == ["b"])
        #expect(object.removeValue(forKey: "missing") == nil)
        #expect(object.removeValue(forKey: "b") == 2)
        #expect(object.isEmpty)
    }

    @Test func largeObjectsStayCorrectAcrossTheIndexThreshold() {
        var object = LiquidObject()
        for number in 0..<40 {
            object["k\(number)"] = .int(number)
        }
        #expect(object.count == 40)
        #expect(object["k0"] == 0)
        #expect(object["k39"] == 39)
        #expect(object["k40"] == nil)
        object["k10"] = "x"
        #expect(object["k10"] == "x")
        object["k5"] = nil
        #expect(object["k6"] == 6)
        #expect(object.keys.firstIndex(of: "k6") == 5)
        for number in 0..<36 where number != 5 {
            object["k\(number)"] = nil
        }
        #expect(object.keys == ["k36", "k37", "k38", "k39"])
        #expect(object["k38"] == 38)
        object["new"] = 1
        #expect(object.keys.last == "new")
    }

    @Test func equalityAndHashIgnoreOrder() {
        let first: LiquidObject = ["a": 1, "b": [2]]
        let second: LiquidObject = ["b": [2], "a": 1]
        #expect(first == second)
        #expect(first.hashValue == second.hashValue)
        #expect(first != ["a": 1])
        #expect(first != ["a": 1, "b": [3]])
        #expect(first != ["a": 1, "c": [2]])
    }

    @Test func removalFromAnIndexedObjectKeepsLookupsRight() {
        var object = LiquidObject((0..<40).map { ("k\($0)", LiquidValue.int($0)) })
        for removed in stride(from: 0, to: 40, by: 3) {
            object.removeValue(forKey: "k\(removed)")
        }
        let kept = (0..<40).filter { !$0.isMultiple(of: 3) }
        #expect(object.keys == kept.map { "k\($0)" })
        #expect(kept.allSatisfy { object["k\($0)"] == .int($0) })
        #expect(object["k3"] == nil)
        object["k3"] = 99
        #expect(object.keys.last == "k3")
        #expect(object["k3"] == 99)
    }

    @Test func removalBelowTheIndexThresholdKeepsLookupsRight() {
        var object = LiquidObject((0..<10).map { ("k\($0)", LiquidValue.int($0)) })
        object.removeValue(forKey: "k0")
        object.removeValue(forKey: "k5")
        #expect(object["k9"] == 9)
        #expect(object["k5"] == nil)
        for value in 10..<20 {
            object["k\(value)"] = .int(value)
        }
        #expect((1..<20).filter { $0 != 5 }.allSatisfy { object["k\($0)"] == .int($0) })
    }

    /// A key longer than every key the object holds is missing without being hashed, which took milliseconds for a
    /// key of megabytes; keys as long as the longest are found, before and after removals.
    @Test(arguments: [3, 20])
    func keysLongerThanAnyHeldAreMissing(count: Int) {
        var object = LiquidObject((0..<count).map { ("k\($0)", .int($0)) })
        let long = String(repeating: "x", count: 100)
        #expect(object[long] == nil)
        #expect(object[String(repeating: "x", count: 4 << 20)] == nil)
        object[long] = 1
        #expect(object[long] == 1)
        object[long] = nil
        #expect(object[long] == nil)
        #expect(object["k1"] == 1)
    }
}
