/// A tag whose body is kept as written instead of being parsed.
enum VerbatimTag {
    /// `{% raw %}…{% endraw %}`: the body renders as written.
    case raw
    /// `{% doc %}…{% enddoc %}`: documentation, which renders nothing.
    case doc

    var name: String {
        switch self {
        case .raw: "raw"
        case .doc: "doc"
        }
    }

    var endName: [UInt8] {
        switch self {
        case .raw: Keyword.endraw
        case .doc: Keyword.enddoc
        }
    }

    /// The tag that may not appear inside the body, if any.
    var forbiddenNested: [UInt8]? {
        switch self {
        case .raw: nil
        case .doc: Keyword.doc
        }
    }

    /// What ends the body.
    var closer: VerbatimCloser {
        VerbatimCloser(name: name, endName: endName, forbiddenNested: forbiddenNested)
    }
}
