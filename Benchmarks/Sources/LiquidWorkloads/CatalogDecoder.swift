import Foundation
import Liquid

/// Decodes the catalog JSON into the globals a render takes, as a host does: with `JSONDecoder` at its edge.
public enum CatalogDecoder {
    /// Decodes `json` into render globals.
    ///
    /// - Parameter json: A JSON object.
    /// - Returns: Its members as globals.
    /// - Throws: `DecodingError` when `json` is not a JSON object.
    public static func globals(from json: String) throws -> [String: LiquidValue] {
        try JSONDecoder().decode([String: LiquidValue].self, from: Data(json.utf8))
    }
}
