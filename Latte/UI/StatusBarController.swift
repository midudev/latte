import AppKit

/// Icono de la barra de menús.
/// Clic izquierdo: acción configurable. Clic derecho (o ⌥/⌃ + clic): la contraria.
final class StatusBarController: NSObject {
    private nonisolated struct Appearance: Equatable, Sendable {
        var isActive: Bool
        var title: String?
        var tooltip: String
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let wake: WakeController
    private let preferences: Preferences
    /// `nil` solo si macOS no da un botón al ítem: sin icono tampoco hay dónde colgar el panel.
    private let panel: PanelController?
    private var observer: AnyObject?

    init(wake: WakeController, preferences: Preferences, openSettings: @escaping () -> Void) {
        self.wake = wake
        self.preferences = preferences
        panel = statusItem.button.map {
            PanelController(wake: wake, preferences: preferences, button: $0, openSettings: openSettings)
        }
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            // El tiempo va a la izquierda (como el % de la batería): el icono no se mueve.
            button.imagePosition = .imageTrailing
        }

        observer = Observer({ [wake, preferences] in
            Appearance(
                isActive: wake.isActive,
                title: preferences.showTimeInMenuBar ? Self.title(for: wake) : nil,
                tooltip: Self.tooltip(for: wake)
            )
        }) { [weak self] appearance in
            self?.apply(appearance)
        }
    }

    func showPanel() { panel?.show() }
    func closePanel() { panel?.close() }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let flags = event?.modifierFlags ?? []
        let isSecondary = event?.type == .rightMouseUp || flags.contains(.control) || flags.contains(.option)

        if (preferences.clickAction == .toggle) != isSecondary {
            closePanel()
            wake.toggle()
        } else {
            panel?.toggle()
        }
    }

    // MARK: - Apariencia

    private func apply(_ appearance: Appearance) {
        guard let button = statusItem.button else { return }
        button.image = appearance.isActive ? Self.activeIcon : Self.idleIcon
        button.toolTip = appearance.tooltip
        if let title = appearance.title {
            button.attributedTitle = NSAttributedString(
                string: title + " ",
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)]
            )
        } else {
            button.title = ""
        }
        button.setAccessibilityLabel(appearance.tooltip)
    }

    /// «15m», o con Claude: «Claude Code» mientras trabaja y «Claude Code · 12m» en el margen.
    private static func title(for wake: WakeController) -> String? {
        let time = wake.remaining.map(Format.compact)
        guard let name = wake.claudeName else { return time }
        return time.map { "\(name) · \($0)" } ?? name
    }

    private static func tooltip(for wake: WakeController) -> String {
        guard wake.isActive else { return String(localized: "Latte: your Mac can sleep") }
        return switch wake.mode {
        case .display: String(localized: "Latte: display on")
        case .screenSaver: String(localized: "Latte: OLED mode")
        }
    }

    /// Solo cambia el contenido de la taza: vacía o con café. Ambos símbolos miden
    /// lo mismo, así el ítem de la barra de menús no cambia de ancho.
    private static let idleIcon = icon("cup.and.saucer")
    private static let activeIcon = icon("cup.and.saucer.fill")

    private static func icon(_ name: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Latte")?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
        image?.isTemplate = true
        return image
    }
}
