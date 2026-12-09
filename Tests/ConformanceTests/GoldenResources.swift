import Foundation
import Liquid
import Testing

/// The vendored Golden Liquid suite and the list of tests skipped from it.
enum GoldenResources {
    /// The Shopify filters the suite calls, defined as identities: a parse-only run only needs the names to exist.
    static let filterNames = [
        "abs", "append", "at_least", "at_most", "base64_decode", "base64_encode", "base64_url_safe_decode",
        "base64_url_safe_encode", "capitalize", "ceil", "compact", "concat", "date", "default", "divided_by",
        "downcase", "escape", "escape_once", "find", "find_index", "first", "floor", "has", "join", "last", "lstrip",
        "map", "minus", "modulo", "newline_to_br", "plus", "prepend", "reject", "remove", "remove_first",
        "remove_last", "replace", "replace_first", "replace_last", "reverse", "round", "rstrip", "size", "slice",
        "sort", "sort_natural", "split", "squish", "strip", "strip_html", "strip_newlines", "sum", "times",
        "truncate", "truncatewords", "uniq", "upcase", "url_decode", "url_encode", "where",
    ]

    static let filters = filterNames.map { name in Filter(name: name) { input, _ in input } }

    static func environment(strict: Bool) -> Environment {
        Environment(syntax: strict ? .strict : .lax, filters: filters)
    }

    static func load<Value: Decodable>(_ type: Value.Type, _ resource: String) throws -> Value {
        let url = try #require(
            Bundle.module.url(forResource: resource, withExtension: "json", subdirectory: "Resources"))
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
}
