/// What `render` sets aside while its partial renders in an isolated scope, restored afterwards.
struct IsolatedScope {
    let frames: [Frame]
    let counters: [ByteKey: Int]
    let registers: Registers
    let includeAllowed: Bool
    let loopBase: Int
}
