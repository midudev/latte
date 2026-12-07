import Observation

/// Observa un valor derivado de modelos `@Observable` y llama a `handler`
/// con el valor inicial y cada vez que cambia.
final class Observer<Value: Equatable & Sendable> {
    private let read: () -> Value
    private let handler: (Value) -> Void
    private var last: Value?

    init(_ read: @escaping () -> Value, handler: @escaping (Value) -> Void) {
        self.read = read
        self.handler = handler
        track()
    }

    private func track() {
        let value = withObservationTracking(read) { [weak self] in
            // `onChange` llega en el willSet: esperamos al siguiente ciclo para leer el valor nuevo.
            Task { @MainActor [weak self] in self?.track() }
        }
        if value != last {
            last = value
            handler(value)
        }
    }
}
