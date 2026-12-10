import Liquid

/// The partials of a liquid-spec case, found as liquid-spec's file system finds them: a name is lowercased and
/// given a `.liquid` extension when it has none, then matched without regard to case.
struct LiquidSpecFileSystem: PartialSource {
    private let files: [String: String]

    /// The files a case gives, by name. liquid-spec's `_error-message` entry, which sets the wording of a missing
    /// file's error, is not a file.
    init(files: [String: String]) {
        self.files = Dictionary(
            files.filter { $0.key != "_error-message" }.map { (Self.fileName($0.key), $0.value) }
        ) { first, _ in first }
    }

    func partial(named name: String) throws -> PartialContent? {
        files[Self.fileName(name)].map(PartialContent.source)
    }

    private static func fileName(_ name: String) -> String {
        let lowercased = name.lowercased()
        return lowercased.hasSuffix(".liquid") ? lowercased : lowercased + ".liquid"
    }
}
