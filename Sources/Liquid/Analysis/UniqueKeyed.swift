/// An entry of an analysis that ``UniqueList`` keeps once: it writes everything it holds into a ``UniqueKey``.
protocol UniqueKeyed {
    func write(into key: inout UniqueKey)
}
