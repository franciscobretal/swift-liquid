/// The filters every ``Environment`` starts with: every standard filter of Shopify Liquid 5.
enum StandardFilters {
    /// The standard set.
    static let all: [Filter] =
        StringFilters.all + ReplaceFilters.all + TruncateFilters.all + [SplitFilter.split] + HTMLFilters.all
        + URLFilters.all + Base64Filters.all + ArrayFilters.all + PropertyFilters.all + SortFilters.all
        + MathFilters.all + [DefaultFilter.filter] + DateFilters.all
}
