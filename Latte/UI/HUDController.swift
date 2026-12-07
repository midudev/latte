import AppKit
import SwiftUI

/// Aviso flotante (estilo volumen/brillo) al usar el atajo de teclado.
final class HUDController {
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func show(isActive: Bool, mode: WakeMode, detail: String, duration: TimeInterval = 1.4) {
        let panel = self.panel ?? makePanel()
        self.panel = panel

        let hosting = NSHostingView(rootView: HUDView(isActive: isActive, mode: mode, detail: detail))
        panel.contentView = hosting
        let size = hosting.fittingSize

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let screen else { return }
        panel.setFrame(NSRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.visibleFrame.minY + 96,
            width: size.width,
            height: size.height
        ), display: true)

        if !panel.isVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            panel.animator().alphaValue = 1
        }

        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled, let panel = self?.panel else { return }
            let fade: TimeInterval = 0.35
            // Sin esperar a la animación (`await` no volvería con la pantalla bloqueada).
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = fade
                panel.animator().alphaValue = 0
            }, completionHandler: nil)
            // Con un temporizador y no al acabar la animación (con la pantalla bloqueada no
            // termina). Si llega otro aviso antes, esta tarea se cancela y no se libera nada.
            try? await Task.sleep(for: .seconds(fade + 0.05))
            guard !Task.isCancelled, let self, self.panel === panel else { return }
            self.panel = nil
            Memory.release(panel)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }
}

private struct HUDView: View {
    var isActive: Bool
    var mode: WakeMode
    var detail: String

    var body: some View {
        VStack(spacing: 10) {
            CupSymbol(isActive: isActive, mode: mode, size: 52)
                .foregroundStyle(isActive ? AnyShapeStyle(mode.gradient) : AnyShapeStyle(.secondary))
                .frame(height: 66)
            Text(isActive ? "Latte activado" : "Latte desactivado")
                .font(.headline)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 24)
        .frame(minWidth: 210)
        .glassEffect(.regular, in: .rect(cornerRadius: 30))
        .padding(24)
    }
}
