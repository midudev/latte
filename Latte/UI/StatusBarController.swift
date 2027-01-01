import AppKit
import SwiftUI

/// Icono de la barra de menús + panel desplegable.
/// Clic izquierdo: acción configurable. Clic derecho (o ⌥/⌃ + clic): la contraria.
///
/// El panel es una ventana propia con Liquid Glass (estilo Centro de Control) y no un
/// `NSPopover`: en macOS 26 cada apertura de un popover reserva ~250 MB de memoria
/// gráfica durante varios segundos; esta ventana se queda en unos 20 MB.
final class StatusBarController: NSObject {
    private nonisolated struct Appearance: Equatable, Sendable {
        var isActive: Bool
        var title: String?
        var tooltip: String
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let wake: WakeController
    private let preferences: Preferences
    private let layout = PanelLayout()
    private let openSettings: () -> Void
    private var observer: AnyObject?

    /// Solo existen mientras el panel está abierto.
    private var panel: MenuBarPanel?
    private var sizeObservation: NSKeyValueObservation?
    private var panelObservers: [NSObjectProtocol] = []
    private var clickMonitor: Any?
    private var pendingReposition: DispatchWorkItem?
    /// Cuándo se cerró el panel por última vez (para que un clic en el icono lo cierre
    /// en lugar de reabrirlo: el botón del ratón lo cierra al bajar y el clic llega al subir).
    private var lastClosed = Date.distantPast

    /// Separación entre la barra de menús y el panel, y margen con los bordes de la pantalla.
    private let gap: CGFloat = 6
    private let screenMargin: CGFloat = 8

    init(wake: WakeController, preferences: Preferences, openSettings: @escaping () -> Void) {
        self.wake = wake
        self.preferences = preferences
        self.openSettings = openSettings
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

    var isPanelShown: Bool { panel != nil }

    // MARK: - Panel

    func showPanel() {
        guard panel == nil, let button = statusItem.button, let screen = button.window?.screen ?? NSScreen.main else { return }
        wake.refreshEnvironment()
        layout.maxHeight = screen.visibleFrame.height - gap - screenMargin

        // El panel se crea al abrirlo y se libera al cerrarlo: cerrado no ocupa memoria
        // ni recalcula nada cuando cambia el estado.
        let hosting = NSHostingController(rootView: PanelView(openSettings: openSettings)
            .environment(wake)
            .environment(preferences)
            .environment(layout))
        hosting.sizingOptions = .preferredContentSize

        let panel = MenuBarPanel()
        panel.contentViewController = hosting
        panel.onCancel = { [weak self] in self?.closePanel() }
        self.panel = panel

        position(panel, size: hosting.sizeThatFits(in: NSSize(width: 344, height: layout.maxHeight)))
        sizeObservation = hosting.observe(\.preferredContentSize, options: [.new]) { [weak self] controller, _ in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel else { return }
                self.position(panel, size: controller.preferredContentSize)
            }
        }

        wake.showsLiveClock = true
        button.highlight(true)
        panel.alphaValue = 0
        // Activamos Latte para que el panel sea la ventana clave y sus controles se vean
        // activos; al pasar a otra app pierde el foco y se cierra solo.
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            panel.animator().alphaValue = 1
        }
        startObserving(panel: panel, button: button)
    }

    func closePanel() {
        guard let panel else { return }
        self.panel = nil
        lastClosed = Date()
        stopObserving()
        sizeObservation = nil
        wake.showsLiveClock = false
        statusItem.button?.highlight(false)

        let fade: TimeInterval = 0.12
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fade
            panel.animator().alphaValue = 0
        }
        // Se libera con un temporizador y no al acabar la animación: con la pantalla
        // bloqueada o apagada la animación no termina y el panel se quedaría en memoria.
        DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.05) {
            Memory.release(panel)
        }
    }

    /// Coloca el panel bajo el icono, centrado y sin salirse de la pantalla.
    private func position(_ panel: NSPanel, size: NSSize) {
        guard size.width > 0, size.height > 0,
              let button = statusItem.button, let barWindow = button.window,
              let screen = barWindow.screen ?? NSScreen.main
        else { return }
        let icon = barWindow.convertToScreen(button.convert(iconRect(in: button), to: nil))
        let visible = screen.visibleFrame
        let top = min(barWindow.frame.minY, visible.maxY) - gap
        let x = min(max(icon.midX - size.width / 2, visible.minX + screenMargin), visible.maxX - size.width - screenMargin)
        let frame = NSRect(x: x.rounded(), y: (top - size.height).rounded(), width: size.width, height: size.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    /// Zona del icono dentro del botón: el panel se centra en ella y no en el botón entero,
    /// así no se desplaza cuando aparece o cambia el tiempo restante.
    private func iconRect(in button: NSStatusBarButton) -> NSRect {
        guard let cell = button.cell, button.image != nil else { return button.bounds }
        let image = cell.imageRect(forBounds: button.bounds)
        return NSRect(x: image.minX, y: button.bounds.minY, width: image.width, height: button.bounds.height)
    }

    /// Cierra el panel al hacer clic fuera o al pasar a otra ventana, y lo recoloca si el
    /// ítem de la barra de menús se mueve. Al aparecer o cambiar el tiempo, la barra primero
    /// ensancha la ventana del ítem y después la desplaza: se recoloca al moverse (estado
    /// final) y, si solo cambia de tamaño, cuando la barra ha terminado de colocarla.
    private func startObserving(panel: NSPanel, button: NSStatusBarButton) {
        let center = NotificationCenter.default
        panelObservers = [
            center.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.closePanel() }
            },
        ]
        if let barWindow = button.window {
            panelObservers += [
                center.addObserver(forName: NSWindow.didMoveNotification, object: barWindow, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.reposition() }
                },
                center.addObserver(forName: NSWindow.didResizeNotification, object: barWindow, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.reposition(after: 0.25) }
                },
            ]
        }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                // Un clic en el propio icono lo gestiona `statusItemClicked`.
                guard let self, !self.isMouseOverStatusItem else { return }
                self.closePanel()
            }
        }
    }

    private func stopObserving() {
        panelObservers.forEach(NotificationCenter.default.removeObserver)
        panelObservers = []
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        pendingReposition?.cancel()
        pendingReposition = nil
    }

    private func reposition(after delay: TimeInterval = 0) {
        pendingReposition?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let panel else { return }
            position(panel, size: panel.frame.size)
        }
        pendingReposition = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private var isMouseOverStatusItem: Bool {
        guard let button = statusItem.button, let window = button.window else { return false }
        return window.convertToScreen(button.convert(button.bounds, to: nil)).contains(NSEvent.mouseLocation)
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let flags = event?.modifierFlags ?? []
        let isSecondary = event?.type == .rightMouseUp || flags.contains(.control) || flags.contains(.option)
        let shouldToggle = (preferences.clickAction == .toggle) != isSecondary

        if shouldToggle {
            closePanel()
            wake.toggle()
        } else if isPanelShown {
            closePanel()
        } else if Date().timeIntervalSince(lastClosed) > 0.3 {
            showPanel()
        }
    }

    // MARK: - Apariencia

    private func apply(_ appearance: Appearance) {
        guard let button = statusItem.button else { return }
        button.image = Self.icon(isActive: appearance.isActive)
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
    private static func icon(isActive: Bool) -> NSImage? {
        let name = isActive ? "cup.and.saucer.fill" : "cup.and.saucer"
        return NSImage(systemSymbolName: name, accessibilityDescription: "Latte")?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
            .map(template)
    }

    private static func template(_ image: NSImage) -> NSImage {
        image.isTemplate = true
        return image
    }
}

/// Ventana del panel: sin bordes, transparente (el vidrio lo pone `PanelView`) y capaz
/// de recibir el teclado (para el selector de hora).
private final class MenuBarPanel: NSPanel {
    var onCancel: (() -> Void)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .statusBar
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }

    /// Esc cierra el panel.
    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
