/// The suites the conformance tests run, as the skip list names them.
enum ConformanceSuite: String, Decodable, Sendable {
    case goldenLiquid = "golden-liquid"
    case liquidSpec = "liquid-spec"
}
