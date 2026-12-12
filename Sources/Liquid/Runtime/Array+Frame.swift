extension [Frame] {
    /// What `name` reads in these scopes, searched from the innermost out, and how many scopes were searched before
    /// the one that holds it: all of them when none does.
    ///
    /// A scope answers with its loop variable, then a variable set in it, then its loop object. A table that holds
    /// nothing is not searched, so a read inside loops hashes its name only for the scopes that hold variables. Each
    /// field is read where the scope is stored: a scope is never copied to be searched.
    func variable(named name: Name) -> (found: Reached?, searched: Int) {
        var searched = 0
        while searched < count {
            let index = count - 1 - searched
            if let elementName = self[index].elementName, elementName.hasSameBytes(as: name) {
                return (.value(self[index].element), searched)
            }
            if !self[index].variables.isEmpty, let value = self[index].variables[ByteKey(text: name.text)] {
                return (.value(value), searched)
            }
            if let loop = self[index].loop, loop.isNamed(name.text) {
                return (.loop(loop.index), searched)
            }
            searched += 1
        }
        return (nil, searched)
    }
}
