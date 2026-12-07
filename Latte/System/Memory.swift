import AppKit

enum Memory {
    /// Suelta por completo una ventana que ya no se ve (panel, ajustes o aviso) con toda
    /// su jerarquía SwiftUI, y devuelve al sistema la memoria que queda libre.
    ///
    /// Quitar solo el `contentViewController` no basta: la vista sigue dentro de la
    /// ventana y AppKit mantiene viva una ventana que nunca se ha cerrado.
    static func release(_ window: NSWindow) {
        window.orderOut(nil)
        window.contentViewController = nil
        window.contentView = nil
        window.close()
        // En el siguiente ciclo, cuando SwiftUI ya ha liberado todo.
        DispatchQueue.main.async {
            malloc_zone_pressure_relief(nil, 0)
        }
    }
}
