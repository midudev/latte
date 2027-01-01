import AppKit
import SwiftUI

/// El panel que se despliega bajo el icono de la barra de menús: lo crea, lo coloca y lo cierra.
///
/// Es una ventana propia con Liquid Glass (estilo Centro de Control) y no un `NSPopover`:
/// en macOS 26 cada apertura de un popover reserva ~250 MB de memoria gráfica durante varios
/// segundos; esta ventana se queda en unos 20 MB.
final class PanelController {
    private let wake: WakeController
    private let preferences: Preferences
    private let button: NSStatusBarButton
    private let openSettings: () -> Void
    private let layout = PanelLayout()

    /// Solo existen mientras el panel está abierto.
    private var panel: MenuBarPanel?
    private var sizeObservation: NSKeyValueObservation?
    private var panelObservers: [NSObjectProtocol] = []
    private var clickMonitor: Any?
    private var pendingReposition: DispatchWorkItem?
    /// Cuándo se cerró por última vez (para que un clic en el icono lo cierre en lugar de
    /// reabrirlo: el botón del ratón lo cierra al bajar y el clic llega al subir).
    private var lastClosed = Date.distantPast

    /// Separación entre la barra de menús y el panel, y margen con los bordes de la pantalla.
    private let gap: CGFloat = 6
    private let screenMargin: CGFloat = 8

    /// `button`: el icono de la barra de menús del que cuelga el panel.
    init(wake: WakeController, preferences: Preferences, button: NSStatusBarButton, openSettings: @escaping () -> Void) {
        self.wake = wake
        self.preferences = preferences
        self.button = button
        self.openSettings = openSettings
    }

    /// Clic en el icono: abre el panel, o lo cierra si está (o estaba hasta ahora mismo) abierto.
    func toggle() {
        if panel != nil {
            close()
        } else if Date().timeIntervalSince(lastClosed) > 0.3 {
            show()
        }
    }

    func show() {
        guard panel == nil, let screen = button.window?.screen ?? NSScreen.main else { return }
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
        panel.onCancel = { [weak self] in self?.close() }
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
        startObserving(panel)
    }

    func close() {
        guard let panel else { return }
        self.panel = nil
        lastClosed = Date()
        stopObserving()
        sizeObservation = nil
        wake.showsLiveClock = false
        button.highlight(false)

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
              let barWindow = button.window,
              let screen = barWindow.screen ?? NSScreen.main
        else { return }
        let icon = barWindow.convertToScreen(button.convert(iconRect, to: nil))
        let visible = screen.visibleFrame
        let top = min(barWindow.frame.minY, visible.maxY) - gap
        let x = min(max(icon.midX - size.width / 2, visible.minX + screenMargin), visible.maxX - size.width - screenMargin)
        let frame = NSRect(x: x.rounded(), y: (top - size.height).rounded(), width: size.width, height: size.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    /// Zona del icono dentro del botón: el panel se centra en ella y no en el botón entero,
    /// así no se desplaza cuando aparece o cambia el tiempo restante.
    private var iconRect: NSRect {
        guard let cell = button.cell, button.image != nil else { return button.bounds }
        let image = cell.imageRect(forBounds: button.bounds)
        return NSRect(x: image.minX, y: button.bounds.minY, width: image.width, height: button.bounds.height)
    }

    /// Cierra el panel al hacer clic fuera o al pasar a otra ventana, y lo recoloca si el
    /// ítem de la barra de menús se mueve. Al aparecer o cambiar el tiempo, la barra primero
    /// ensancha la ventana del ítem y después la desplaza: se recoloca al moverse (estado
    /// final) y, si solo cambia de tamaño, cuando la barra ha terminado de colocarla.
    private func startObserving(_ panel: NSPanel) {
        let center = NotificationCenter.default
        panelObservers = [
            center.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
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
                // Un clic en el propio icono lo gestiona `StatusBarController`.
                guard let self, !self.isMouseOverButton else { return }
                self.close()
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

    private var isMouseOverButton: Bool {
        guard let window = button.window else { return false }
        return window.convertToScreen(button.convert(button.bounds, to: nil)).contains(NSEvent.mouseLocation)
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
