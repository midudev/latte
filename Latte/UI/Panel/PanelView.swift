import SwiftUI

/// Alto máximo disponible para el panel (lo fija la barra de menús según la pantalla).
@Observable
final class PanelLayout {
    var maxHeight: CGFloat = 900
}

/// Panel que se despliega desde la barra de menús.
struct PanelView: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences
    @Environment(PanelLayout.self) private var layout
    var openSettings: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var contentHeight: CGFloat = 560

    private let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    var body: some View {
        // En pantallas bajas el contenido se desplaza en lugar de cortarse.
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { contentHeight = $0 }
        }
        .scrollDisabled(contentHeight <= layout.maxHeight)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 344, height: min(contentHeight, layout.maxHeight))
        .background { glow }
        .glassEffect(.regular, in: shape)
    }

    /// Luz del color del modo tras la taza: se ve de un vistazo que Latte está activo.
    private var glow: some View {
        shape
            .fill(RadialGradient(
                colors: [wake.mode.tint.opacity(0.30), wake.mode.tint.opacity(0)],
                center: UnitPoint(x: 0.5, y: 0.22), startRadius: 0, endRadius: 260
            ))
            .opacity(wake.isActive ? 1 : 0)
    }

    private var content: some View {
        VStack(spacing: 16) {
            header

            VStack(spacing: 10) {
                PowerDial()
                SessionDetail()
            }

            // Junto a la taza: explican por qué está activa o piden una respuesta.
            Banners()

            DurationGrid()

            ModePicker()

            // Debajo de su modo y al final: al cambiar de modo nada de lo anterior se mueve.
            if wake.mode == .screenSaver {
                OLEDCard()
                    .transition(.opacity)
            }

            footer
        }
        .padding(18)
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: wake.mode)
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: wake.isActive)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Latte")
                    .font(.headline)
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.softLabel)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
            }

            Spacer()

            Button(action: openSettings) {
                Image(systemName: "gearshape.fill")
                    .frame(width: 28)
            }
            .buttonStyle(PanelButtonStyle(mode: wake.mode, height: 28, cornerRadius: 14))
            .help("Latte settings")
            .accessibilityLabel("Settings")
        }
    }

    private var statusColor: AnyShapeStyle {
        if wake.isActive { return AnyShapeStyle(wake.mode.accent) }
        return wake.pausedForBattery ? AnyShapeStyle(.orange) : AnyShapeStyle(.softLabel)
    }

    private var statusText: String {
        if wake.isActive {
            return wake.mode == .display ? String(localized: "Awake · display on") : String(localized: "Awake · OLED mode")
        }
        return wake.pausedForBattery ? String(localized: "Paused for low battery") : String(localized: "Your Mac can sleep")
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Divider()
            HStack(spacing: 8) {
                if let hotKey = preferences.hotKey {
                    HStack(spacing: 8) {
                        KeyCaps(combo: hotKey)
                        Text("turns Latte on or off")
                            .foregroundStyle(.softLabel)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .accessibilityElement(children: .combine)
                    .help("Works in any app")
                }
                Spacer(minLength: 0)
                // Con texto y no con ⏻, que junto a la taza parece encender y apagar Latte.
                Button { NSApp.terminate(nil) } label: {
                    Text("Quit").padding(.horizontal, 10)
                }
                .buttonStyle(PanelButtonStyle(mode: wake.mode, height: 22, cornerRadius: 11))
                .help("Quit Latte")
            }
            .font(.caption)
        }
    }
}

/// Un atajo dibujado como teclas: ⌃ ⌥ ⌘ L.
private struct KeyCaps: View {
    var combo: HotKeyCombo

    var body: some View {
        HStack(spacing: 3) {
            ForEach(combo.keys, id: \.self) { key in
                Text(key)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .padding(.horizontal, 4)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(Color.primary.opacity(0.1), in: .rect(cornerRadius: 5))
            }
        }
        // Las teclas no encogen («Espacio»): si falta sitio, lo cede el texto de al lado.
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel(combo.display)
    }
}

/// Línea bajo el dial: hasta cuándo dura la sesión y botón para alargarla.
private struct SessionDetail: View {
    @Environment(WakeController.self) private var wake

    var body: some View {
        Group {
            if let session = wake.session {
                if let end = session.end {
                    extendable("Until \(end.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
                } else {
                    Label("Since \(session.start.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
                }
            } else if wake.isClaudeHolding, let end = wake.claudeHold?.graceEnd {
                let time = end.formatted(date: .omitted, time: .shortened)
                // Con la detección apagada no sabemos si Claude ha terminado.
                extendable(
                    wake.preferences.claudeWatch ? "Claude finished · until \(time)" : "Claude detection off · until \(time)",
                    systemImage: "sparkle"
                )
            } else if wake.isClaudeHolding {
                Label("While Claude works, then \(ClaudePolicy.graceMinutes) min more", systemImage: "sparkle")
            } else if wake.isAutomatic {
                Label {
                    Text(automaticText)
                } icon: {
                    if let app = wake.automaticApps.first {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                            .resizable()
                            .frame(width: 18, height: 18)
                    }
                }
            } else {
                // Qué pasará al pulsar la taza.
                let minutes = wake.preferences.lastDuration
                Text(minutes == 0 ? "No time limit" : "For \(Format.duration(minutes: minutes))")
            }
        }
        .font(.callout)
        .foregroundStyle(.softLabel)
        .labelIconToTitleSpacing(6)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(height: 24)
    }

    private func extendable(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 10) {
            Label(title, systemImage: systemImage)
            Button { wake.extend(minutes: 15) } label: {
                Text("+15 min")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
            }
            .buttonStyle(PanelButtonStyle(mode: wake.mode, height: 24, cornerRadius: 12))
        }
    }

    /// Concuerda con el número de apps: «Mientras Keynote siga abierta», «Mientras Keynote y Zoom sigan abiertas».
    private var automaticText: String {
        let names = wake.automaticApps.map(\.name)
        let list = names.formatted(.list(type: .and))
        return names.count == 1
            ? String(localized: "While \(list) is open")
            : String(localized: "While \(list) are open")
    }
}
