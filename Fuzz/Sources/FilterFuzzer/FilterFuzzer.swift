import FuzzSupport

#if FUZZING
    /// libFuzzer's entry point: runs one input.
    @_cdecl("LLVMFuzzerTestOneInput")
    public func fuzz(_ data: UnsafePointer<UInt8>?, _ size: Int) -> CInt {
        FilterHarness.run(data.map { Array(UnsafeBufferPointer(start: $0, count: size)) } ?? [])
        return 0
    }
#else
    /// Replays the saved inputs named on the command line.
    @main
    enum FilterFuzzer {
        static func main() throws {
            try FuzzReplay.run(FilterHarness.run)
        }
    }
#endif
