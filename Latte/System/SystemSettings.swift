import AppKit

/// Enlaces a los paneles de Ajustes del Sistema.
enum SystemSettings {
    static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openLockScreen() { open("com.apple.Lock-Screen-Settings.extension") }
    static func openScreenSaver() { open("com.apple.ScreenSaver-Settings.extension") }
}
