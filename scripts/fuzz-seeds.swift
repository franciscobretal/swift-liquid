// Writes the seed corpora of the fuzzers in Fuzz/ from the Golden Liquid and liquid-spec cases.
//
// Usage: swift scripts/fuzz-seeds.swift <conformance resources directory> <output directory>
//
// Each harness reads a few configuration bytes before its document (Fuzz/Sources/FuzzSupport); seeds start with
// zeros, the harness's first choice of every option, for half the cases and with bytes varied by case for the rest.
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: fuzz-seeds.swift <resources> <output>\n".utf8))
    exit(2)
}
let resources = URL(fileURLWithPath: arguments[1])
let output = URL(fileURLWithPath: arguments[2])

func json(_ name: String) throws -> [String: Any] {
    let data = try Data(contentsOf: resources.appendingPathComponent(name))
    return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
}

struct Case {
    let template: String
    let partials: [String]
    let data: Any?
}

func cases() throws -> [Case] {
    let golden = (try json("golden_liquid.json")["tests"] as? [[String: Any]] ?? []).map { test in
        Case(
            template: test["template"] as? String ?? "",
            partials: (test["templates"] as? [String: String] ?? [:]).sorted { $0.key < $1.key }.map(\.value),
            data: test["data"])
    }
    let spec = (try json("liquid_spec.json")["cases"] as? [[String: Any]] ?? []).map { test in
        Case(
            template: test["template"] as? String ?? "",
            partials: (test["filesystem"] as? [String: String] ?? [:]).sorted { $0.key < $1.key }.map(\.value),
            data: test["environment"])
    }
    return golden + spec
}

func configuration(_ count: Int, _ index: Int) -> [UInt8] {
    guard index % 2 == 1 else {
        return Array(repeating: 0, count: count)
    }
    return (0..<count).map { UInt8(truncatingIfNeeded: (index &* 31 &+ $0 &* 7) % 5) }
}

func write(_ bytes: [UInt8], _ target: String, _ index: Int) throws {
    let folder = output.appendingPathComponent(target)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(bytes).write(to: folder.appendingPathComponent(String(format: "seed-%05d", index)))
}

let all = try cases()
for (index, test) in all.enumerated() {
    let document = ([test.template] + test.partials).joined(separator: "\u{1}")
    try write(configuration(7, index) + Array(test.template.utf8), "parser", index)
    try write(configuration(14, index) + Array(document.utf8), "render", index)
    try write(configuration(9, index) + Array(document.utf8), "analysis", index)
    if let data = test.data, JSONSerialization.isValidJSONObject(data) {
        let json = try JSONSerialization.data(withJSONObject: data, options: [.sortedKeys, .fragmentsAllowed])
        try write(configuration(1, index) + Array(json), "json", index)
    }
}
// The filter harness picks a filter by its first two bytes: a few seeds per filter, with values of every kind.
for index in 0..<600 {
    let filter = [UInt8((index / 6) >> 8), UInt8(truncatingIfNeeded: index / 6)]
    let values = (0..<48).map { UInt8(truncatingIfNeeded: ($0 &* 37 &+ index &* 11) % 251) }
    try write(filter + configuration(9, index) + values, "filters", index)
}
print("fuzz-seeds: \(all.count) cases written to \(output.path)")
