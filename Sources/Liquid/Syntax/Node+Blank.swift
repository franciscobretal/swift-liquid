extension Node {
    var isText: Bool {
        guard case .text = self else {
            return false
        }
        return true
    }
}
