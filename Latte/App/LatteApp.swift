import AppKit

/// Punto de entrada en AppKit puro. Latte vive en la barra de menús: el ciclo de vida de
/// SwiftUI (escenas) solo ocuparía memoria desde el arranque. SwiftUI se carga para el
/// panel y los ajustes cuando se abren.
@main
enum LatteApp {
    static func main() {
        useSpaceEfficientMalloc()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.mainMenu = mainMenu()
        withExtendedLifetime(delegate) { app.run() }
    }

    /// Malloc en modo «ahorro de memoria» (unos 3 MB menos en reposo y 9 MB menos tras usar
    /// el panel). Malloc lee la variable al arrancar el proceso, así que si no viene puesta
    /// (`LSEnvironment` de Info.plist la pone al abrir desde Finder o Spotlight, pero no
    /// desde la terminal y quizá tampoco al iniciar sesión) Latte se reemplaza a sí mismo con
    /// `execv`: mismo proceso y PID, antes de crear nada. Solo en Release, para no
    /// interferir con el depurador.
    private static func useSpaceEfficientMalloc() {
        #if !DEBUG
        let key = "MallocSpaceEfficient"
        guard getenv(key) == nil, setenv(key, "1", 1) == 0,
              let executable = Bundle.main.executablePath
        else { return }
        let arguments = [executable] + CommandLine.arguments.dropFirst()
        var argv = arguments.map { strdup($0) } + [nil]
        execv(executable, &argv)
        // Si `execv` falla, seguimos con el malloc normal.
        #endif
    }

    /// Menú mínimo para los atajos estándar (la barra no se ve: Latte es un agente).
    private static func mainMenu() -> NSMenu {
        func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: title)
            items.forEach(submenu.addItem)
            item.submenu = submenu
            return item
        }
        func item(_ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            return item
        }

        let main = NSMenu()
        main.addItem(menu("Latte", [
            item("Ajustes…", #selector(AppDelegate.showSettingsFromMenu(_:)), ","),
            .separator(),
            item("Salir de Latte", #selector(NSApplication.terminate(_:)), "q"),
        ]))
        main.addItem(menu("Archivo", [
            item("Cerrar", #selector(NSWindow.performClose(_:)), "w"),
        ]))
        main.addItem(menu("Edición", [
            item("Deshacer", Selector(("undo:")), "z"),
            item("Rehacer", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cortar", #selector(NSText.cut(_:)), "x"),
            item("Copiar", #selector(NSText.copy(_:)), "c"),
            item("Pegar", #selector(NSText.paste(_:)), "v"),
            item("Seleccionar todo", #selector(NSText.selectAll(_:)), "a"),
        ]))
        main.addItem(menu("Ventana", [
            item("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m"),
        ]))
        return main
    }
}
