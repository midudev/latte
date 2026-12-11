import SwiftUI

/// Avisos contextuales: activación automática por apps y batería baja.
struct Banners: View {
    @Environment(WakeController.self) private var wake

    var body: some View {
        VStack(spacing: 8) {
            if wake.claudeNeedsAnswer {
                ClaudeQuestion()
            }

            if wake.isAutomatic, let app = wake.automaticApps.first {
                banner(tint: wake.mode.tint) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable()
                        .frame(width: 22, height: 22)
                } text: {
                    Text("Turned on automatically by **\(app.name)**")
                }
            } else if wake.session == nil, !wake.suppressedTriggers.isEmpty, !wake.triggers.running.isEmpty {
                banner(tint: .gray) {
                    Image(systemName: "pause.circle.fill").foregroundStyle(.secondary)
                } text: {
                    Text("Automation paused until you quit \(wake.triggers.running.map(\.name).formatted(.list(type: .and)))")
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
        let level = level.formatted(.percent)
        if wake.pausedForBattery, !wake.isActive {
            return String(localized: "Latte paused: battery at \(level)")
        }
        guard wake.isBatteryLow else { return nil }
        if wake.session != nil {
            return String(localized: "Battery at \(level): staying on because you asked")
        }
        if !wake.triggers.running.isEmpty {
            return String(localized: "Battery at \(level): your apps won’t turn Latte on")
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

/// Claude está trabajando y Latte está apagado: ¿lo mantenemos despierto?
private struct ClaudeQuestion: View {
    @Environment(WakeController.self) private var wake

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "sparkle")
                    .font(.title3)
                    .foregroundStyle(wake.mode.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                    Text("Keep your Mac awake until it finishes, plus \(Preferences.claudeGraceMinutes) minutes?")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Not now") { wake.declineClaude() }
                    .buttonStyle(.glass)
                Button("Keep awake") { wake.keepAwakeForClaude() }
                    .buttonStyle(.glassProminent)
                    .tint(wake.mode.tint)
            }
            .controlSize(.small)
        }
        .padding(12)
        .card(tint: wake.mode.tint, cornerRadius: 12)
    }

    private var title: String {
        wake.claude.working == .app
            ? String(localized: "Claude is answering")
            : String(localized: "Claude Code is working")
    }
}
