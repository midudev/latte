import AppKit
import SwiftUI

/// Ventana de ajustes. La gestionamos a mano porque Latte no tiene Dock ni ventanas de escena.
/// Se crea al abrirla y se libera al cerrarla, para no ocupar memoria el resto del tiempo.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let wake: WakeController
    private let preferences: Preferences
    private let navigation = SettingsNavigation()
    private var window: NSWindow?
    private var titleObserver: AnyObject?

    init(wake: WakeController, preferences: Preferences) {
        self.wake = wake
        self.preferences = preferences
        super.init()
    }

    func show(pane: SettingsPane? = nil) {
        if let pane { navigation.selection = pane }
        let window = self.window ?? makeWindow()
        self.window = window
        wake.refreshEnvironment()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let root = SettingsView()
            .environment(wake)
            .environment(preferences)
            .environment(navigation)
        let hosting = NSHostingController(rootView: root)
        hosting.sceneBridgingOptions = [.toolbars]

        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 720, height: 600))
        // Centrada la primera vez; después, donde la dejó el usuario.
        window.center()
        window.setFrameAutosaveName("LatteSettingsWindow")
        window.delegate = self
        titleObserver = Observer({ [navigation] in navigation.selection.title }) { [weak window] title in
            window?.title = title
        }
        return window
    }

    func windowWillClose(_ notification: Notification) {
        // Soltamos la ventana (y toda su jerarquía SwiftUI) en cuanto termina de cerrarse.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window, !window.isVisible else { return }
            window.delegate = nil
            self.window = nil
            titleObserver = nil
            Memory.release(window)
        }
    }
}
