import Liquid
import LiquidWorkloads
import Testing

@Suite struct WorkloadTests {
    static let globals: [String: LiquidValue] = (try? CatalogDecoder.globals(from: Catalog.json)) ?? [:]

    @Test(arguments: Workloads.all.filter(\.rendersToo).map(\.name))
    func rendersWithEveryVariableDefined(_ name: String) throws {
        let workload = try #require(Workloads.all.first { $0.name == name })
        // Undefined variables render nothing by default, so a misspelt path would quietly measure less work.
        let strict = Environment(undefined: .strict)
        let environment = Environment(
            undefined: .strict, partials: try ParsedPartials(workload.partials, environment: strict))
        let output = try environment.parse(workload.source, name: name).render(Self.globals)
        #expect(output.utf8.count > 20_000)
    }

    @Test func everyWorkloadParsesAsBenchmarked() throws {
        for workload in Workloads.all {
            let prepared = try PreparedWorkload(workload)
            _ = try prepared.parse()
        }
    }

    /// Analysis benchmarks measure a whole analysis: every partial followed, and every limit far away.
    @Test func everyWorkloadIsAnalysedWhole() throws {
        for workload in Workloads.all {
            let analysis = try PreparedWorkload(workload).analyze()
            #expect(analysis.problems.isEmpty, "\(workload.name)")
            #expect(analysis.omittedPartialCount == 0, "\(workload.name)")
            #expect(!analysis.variables.isEmpty, "\(workload.name)")
        }
    }

    @Test func outputHeavyPageEscapesItsValues() throws {
        let output = try PreparedWorkload(Workloads.outputHeavy).render(Self.globals)
        #expect(output.contains("Spring &quot;Sale&quot; &amp; Clearance &lt;2026&gt;"))
        #expect(output.split(separator: "\n").count == 2_000)
    }

    @Test func productListingShowsEveryProductAndVariant() throws {
        let output = try PreparedWorkload(Workloads.productListing).render(Self.globals)
        #expect(output.components(separatedBy: "<li class=\"product").count - 1 == Catalog.productCount)
        #expect(output.contains("EUR"))
    }

    @Test func nestedLoopsReachTheInnermostIteration() throws {
        let output = try PreparedWorkload(Workloads.nestedLoops).render(Self.globals)
        #expect(output.contains("12.12.12.12|12"))
        #expect(output.split(separator: " ").count >= 20_736)
    }

    @Test func layoutRendersEveryCard() throws {
        let output = try PreparedWorkload(Workloads.layoutWithPartials).render(Self.globals)
        #expect(output.components(separatedBy: "<article class=\"card\"").count - 1 == 200)
        #expect(output.contains("<nav>"))
        #expect(output.contains("<footer>"))
    }

    @Test func deepLookupsReachTheirLeaves() throws {
        let output = try PreparedWorkload(Workloads.deepLookups).render(Self.globals)
        #expect(output.components(separatedBy: "#1a2b3c").count - 1 == Catalog.productCount)
        #expect(output.contains("Zürich &amp; Bern"))
    }

    @Test func arrayFiltersReachTheirProperties() throws {
        let output = try PreparedWorkload(Workloads.arrayFilters).render(Self.globals)
        // `map: "title"` joins variant titles such as `M / Navy`, and `where: "available" | size` counts some.
        #expect(output.contains(#/[XSML]{1,2} / [A-Z][a-z]+ \| [XSML]{1,2} / /#))
        #expect(output.contains(#/ [1-5]\n/#))
    }

    @Test func largeTemplateIsLarge() {
        let size = Workloads.largeTemplate.source.utf8.count
        #expect((200_000...300_000).contains(size), "\(size) bytes")
    }

    @Test func catalogIsTheSameOnEveryBuild() throws {
        // The allocation baseline was recorded with this catalog; a change to it must re-record the baseline.
        #expect(Self.fnv1a(Catalog.json) == Self.recordedCatalogHash, "FNV-1a \(Self.fnv1a(Catalog.json))")
        let products = try #require(Self.globals["collection"]?["products"])
        #expect(products.count == Catalog.productCount)
    }
}

extension WorkloadTests {
    static let recordedCatalogHash: UInt64 = 12_667_400_068_873_564_481

    static func fnv1a(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }
}

extension LiquidValue {
    fileprivate subscript(key: String) -> LiquidValue? {
        guard case .object(let object) = self else {
            return nil
        }
        return object[key]
    }

    fileprivate var count: Int? {
        guard case .array(let elements) = self else {
            return nil
        }
        return elements.count
    }
}
