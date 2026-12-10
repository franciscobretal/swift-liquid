/// The state tags keep between their runs in one render: `cycle` positions, where `offset: continue` resumes, and
/// what the last `ifchanged` wrote. A `render` partial starts with empty registers and its changes stay inside it,
/// as Shopify's isolated context starts with fresh registers.
struct Registers {
    var cycles: [CycleKey: Int] = [:]
    var forOffsets: [String: Int] = [:]
    var lastIfchanged: String?
}
