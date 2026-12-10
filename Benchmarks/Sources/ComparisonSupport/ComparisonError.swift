/// A failure setting up a comparison.
public enum ComparisonError: Error, CustomStringConvertible {
    /// The catalog did not decode to an object.
    case notAnObject
    /// The engine's output differs from this library's, so its render is not compared; the text says where.
    case outputDiffers(String)

    /// What went wrong, for the benchmark report.
    public var description: String {
        switch self {
        case .notAnObject: "The catalog did not decode to an object"
        case .outputDiffers(let difference): "Not compared: the output differs from swift-liquid's: \(difference)"
        }
    }
}
