/// The state tags keep between their runs in one render: `cycle` positions, where `offset: continue` resumes, what
/// the last `ifchanged` wrote, and the host's registers that custom tags read and set. A `render` partial starts
/// with empty standard registers and a copy of the host's, and its changes stay inside it, as Shopify's isolated
/// context starts with fresh registers layered over its caller's.
struct Registers {
    var cycles: [CycleKey: Int] = [:]
    var forOffsets: [ByteKey: Int] = [:]
    var lastIfchanged: String?
    /// The registers of ``RenderOptions/registers`` and what custom tags set.
    var custom: [String: any Sendable] = [:]
}
