import Liquid

/// A drop that renders a template of its own for every key read, with the value a ``SelfStash`` kept as its global
/// `o`: host code that starts a render while a filter of another render is running.
final class RenderingDrop: LiquidDrop {
    let template: Template
    let stash: SelfStash

    init(template: Template, stash: SelfStash) {
        self.template = template
        self.stash = stash
    }

    func value(for key: String) -> LiquidValue? {
        guard let kept = stash.value else {
            return "nothing kept"
        }
        return (try? template.render(["o": kept])).map(LiquidValue.string) ?? "failed"
    }
}
