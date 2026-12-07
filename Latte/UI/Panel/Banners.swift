import SwiftUI

/// Avisos contextuales: activación automática por apps y batería baja.
struct Banners: View {
    @Environment(WakeController.self) private var wake

    var body: some View {
        VStack(spacing: 8) {
            if wake.isAutomatic, let app = wake.automaticApps.first {
                banner(tint: wake.mode.tint) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable()
                        .frame(width: 22, height: 22)
                } text: {
                    Text("Activado automáticamente por **\(app.name)**")
                }
            } else if wake.session == nil, !wake.suppressedTriggers.isEmpty, !wake.triggers.running.isEmpty {
                banner(tint: .gray) {
                    Image(systemName: "pause.circle.fill").foregroundStyle(.secondary)
                } text: {
                    Text("Automatización en pausa hasta que cierres \(wake.triggers.running.map(\.name).joined(separator: ", "))")
                }
            }

            if let level = wake.battery.status?.level, let message = batteryMessage(level: level) {
                banner(tint: .orange) {
                    Image(systemName: "battery.25percent").foregroundStyle(.orange)
                } text: {
                    Text(message)
                }
            }
        }
    }

    private func batteryMessage(level: Int) -> String? {
        if wake.pausedForBattery, !wake.isActive {
            return "Latte se ha pausado: batería al \(level) %"
        }
        guard wake.isBatteryLow else { return nil }
        if wake.session != nil {
            return "Batería al \(level) %: sigue activo porque lo has pedido tú"
        }
        if !wake.triggers.running.isEmpty {
            return "Batería al \(level) %: tus apps no activarán Latte"
        }
        return nil
    }

    private func banner(tint: Color, @ViewBuilder icon: () -> some View, @ViewBuilder text: () -> Text) -> some View {
        HStack(spacing: 10) {
            icon()
            text()
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .card(tint: tint, cornerRadius: 12)
    }
}
