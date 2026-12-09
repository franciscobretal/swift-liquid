extension Parser {
    /// `render 'name'` or `include name`, then optionally `with value` or `for collection`, `as alias`, and keyword
    /// arguments, each optionally preceded by a comma. Lax and warn modes fall back to Shopify's lax regexes.
    func parsePartial(_ head: TagHead, isRender: Bool) throws -> PartialNode {
        var strict = expressionParser(head)
        return try context.withLaxFallback(
            strict: { try strict.parsePartial(head, isRender: isRender) },
            lax: { isRender ? try laxParser(head).render() : try laxParser(head).include() })
    }
}

extension ExpressionParser {
    mutating func parsePartial(_ head: TagHead, isRender: Bool) throws -> PartialNode {
        let name = try parsePartialName(isRender: isRender)
        if current.kind == .comma {
            advance()
        }
        let binding = try parsePartialBinding()
        let alias = try parsePartialAlias()
        let arguments = try parsePartialArguments()
        return PartialNode(name: name, binding: binding, alias: alias, arguments: arguments, sourceOffset: head.offset)
    }

    mutating func parsePartialName(isRender: Bool) throws -> PartialName {
        guard isRender else {
            let name = try parseExpression()
            guard case .literal(.string(let literal)) = name else {
                return .dynamic(name)
            }
            return .literal(literal)
        }
        guard current.kind == .string else {
            throw error("Syntax error in tag 'render' - Template name must be a quoted string")
        }
        let name = context.text((current.start + 1)..<(current.end - 1))
        advance()
        return .literal(name)
    }

    mutating func parsePartialBinding() throws -> PartialBinding? {
        if isKeyword(Keyword.with) {
            advance()
            return .with(try parseExpression())
        }
        guard isKeyword(Keyword.forKeyword) else {
            return nil
        }
        advance()
        return .for(try parseExpression())
    }

    mutating func parsePartialAlias() throws -> String? {
        guard isKeyword(Keyword.asKeyword) else {
            return nil
        }
        advance()
        return try consumeIdentifier()
    }

    mutating func parsePartialArguments() throws -> [KeywordArgument] {
        var arguments: [KeywordArgument] = []
        while current.kind != .end {
            if current.kind == .comma {
                advance()
            }
            guard let argument = try parseKeywordArgument() else {
                throw unexpected(expecting: "an argument such as 'name: value'")
            }
            arguments.append(argument)
        }
        return arguments
    }
}
