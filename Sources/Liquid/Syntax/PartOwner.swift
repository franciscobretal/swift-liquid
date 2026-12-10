/// The identity of one custom tag in one parse, shared by the expressions and bodies its parsers handed out.
///
/// Analysis accepts from a node only the parts it owns. An offset alone would not tell them apart: the same tag at
/// the same offset of another template, or of another parse of the same source, hands out parts that are not this
/// node's. A reference compared by identity does, and holding it keeps the identity from being reused.
final class PartOwner: Sendable {}
