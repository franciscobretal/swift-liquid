import FuzzSupport

#if FUZZING
    /// libFuzzer's entry point: runs one input.
    @_cdecl("LLVMFuzzerTestOneInput")
    public func fuzz(_ data: UnsafePointer<UInt8>?, _ size: Int) -> CInt {
        AnalysisHarness.run(data.map { Array(UnsafeBufferPointer(start: $0, count: size)) } ?? [])
        return 0
    }
#else
    /// Replays the saved inputs named on the command line.
    @main
    enum AnalysisFuzzer {
        static func main() throws {
            try FuzzReplay.run(AnalysisHarness.run)
        }
    }
#endif
