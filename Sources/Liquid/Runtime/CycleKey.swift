/// What a `cycle` tag keeps its position under: its group's value, or, without a group, the values it lists, so
/// that cycles listing the same values share a position, as in Shopify.
enum CycleKey: Hashable {
    /// `{% cycle group: … %}`: the group evaluated.
    case group(LiquidValue)
    /// A cycle without a group.
    case values([Expression])
}
