import OSLog

extension Logger {
    /// Registro de Latte. Para verlo en directo:
    /// `log stream --level debug --predicate 'subsystem == "app.latte.Latte"'`
    nonisolated init(category: String) {
        self.init(subsystem: "app.latte.Latte", category: category)
    }
}
