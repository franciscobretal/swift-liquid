/// A position in a template's source, reported with errors and warnings.
///
/// The parser works with byte offsets and resolves one to a line and column only when it reports something, so a
/// template that parses cleanly never pays for locations.
public struct TemplateLocation: Sendable, Hashable {
    /// The name the template was parsed with.
    public let templateName: String
    /// The line, counted from 1.
    public let line: Int
    /// The column, counted from 1 in Unicode scalars.
    public let column: Int
    /// The offset from the start of the source, in UTF-8 bytes.
    public let offset: Int

    /// Creates a location.
    ///
    /// - Parameters:
    ///   - templateName: The name the template was parsed with.
    ///   - line: The line, counted from 1.
    ///   - column: The column, counted from 1 in Unicode scalars.
    ///   - offset: The offset from the start of the source, in UTF-8 bytes.
    public init(templateName: String, line: Int, column: Int, offset: Int) {
        self.templateName = templateName
        self.line = line
        self.column = column
        self.offset = offset
    }
}

extension TemplateLocation: CustomStringConvertible {
    /// `name:line:column`, or `line:column` for an unnamed template.
    public var description: String {
        templateName.isEmpty ? "\(line):\(column)" : "\(templateName):\(line):\(column)"
    }
}
