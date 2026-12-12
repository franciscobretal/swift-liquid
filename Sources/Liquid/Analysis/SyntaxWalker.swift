/// Goes through syntax trees in source order, one event at a time, on a stack of its own rather than the native
/// one, so a walk takes no more native stack however deep the tree or the chain of partials it is given.
///
/// It resolves each node's location as it reaches it, with one ``SourceLocator`` per template, so resolving every
/// location costs about one pass over each source each time the walk goes through it.
struct SyntaxWalker {
    private var frames: [WalkFrame] = []
    private var locators: [SourceLocator] = []
    private var roots: [[Node]] = []
    /// For each numbered template, the number of its name: templates of the same name share one.
    private var names: [Int] = []
    private var nameNumbers: [ByteKey: Int] = [:]

    /// A walker over `template`'s nodes, numbered 0.
    init(_ template: Template) {
        push(template.nodes.walkItems, template: add(template))
    }

    /// Numbers `template` so that items of it can be pushed, and returns its number.
    mutating func add(_ template: Template) -> Int {
        locators.append(SourceLocator(source: template.source, templateName: template.name))
        roots.append(template.nodes)
        let name = ByteKey(text: template.name)
        let number = nameNumbers[name] ?? nameNumbers.count
        nameNumbers[name] = number
        names.append(number)
        return locators.count - 1
    }

    /// The top-level nodes of the numbered template.
    func nodes(of template: Int) -> [WalkItem] {
        roots[template].walkItems
    }

    /// Goes through `items` of the numbered template before whatever comes next.
    mutating func push(_ items: [WalkItem], template: Int) {
        frames.append(WalkFrame(node: nil, items: items, template: template))
    }

    /// Skips the children of the node just entered.
    mutating func skipChildren() {
        guard let last = frames.indices.last else {
            return
        }
        frames[last].position = frames[last].items.count
    }

    /// The template the next items belong to.
    var currentTemplate: Int {
        frames.last?.template ?? 0
    }

    /// The location of `offset` in the numbered template.
    mutating func location(at offset: Int, template: Int) -> TemplateLocation {
        locators[template].location(at: offset)
    }

    /// The place of `offset` in the numbered template.
    mutating func place(at offset: Int, template: Int) -> Place {
        Place(location: location(at: offset, template: template), name: names[template])
    }

    /// The place of a location the walk resolved in the numbered template.
    func place(of location: TemplateLocation, template: Int) -> Place {
        Place(location: location, name: names[template])
    }

    /// The size of the numbered template's source, in bytes.
    func sourceBytes(of template: Int) -> Int {
        locators[template].byteCount
    }

    /// The next event, or `nil` when the walk is over.
    mutating func next() -> WalkEvent? {
        while let last = frames.indices.last {
            let frame = frames[last]
            guard frame.position < frame.items.count else {
                frames.removeLast()
                if let node = frame.node {
                    return .leave(node)
                }
                continue
            }
            frames[last].position += 1
            switch frame.items[frame.position] {
            case .action(let action):
                return .action(action, template: frame.template)
            case .element(let element):
                let node = SyntaxNode(element, location: location(at: element.sourceOffset, template: frame.template))
                frames.append(WalkFrame(node: node, items: element.children, template: frame.template))
                return .enter(node)
            }
        }
        return nil
    }
}
