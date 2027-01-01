import SwiftUI

/// Duraciones rápidas: un clic activa (o reinicia) la sesión con ese tiempo.
struct DurationGrid: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    @State private var showsUntil = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Keep awake for")

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Preferences.durationOptions, id: \.self) { minutes in
                    chip(emphasis(minutes: minutes)) {
                        wake.start(minutes: minutes)
                        showsUntil = false
                    } label: {
                        if minutes == 0 {
                            Image(systemName: "infinity").accessibilityLabel("No time limit")
                        } else {
                            Text(Format.duration(minutes: minutes))
                        }
                    }
                    .help(minutes == 0 ? String(localized: "No time limit") : String(localized: "For \(Format.duration(minutes: minutes))"))
                }

                chip(untilEmphasis) {
                    withAnimation(.spring(duration: 0.3)) { showsUntil.toggle() }
                } label: {
                    Text("Until…")
                }
                .help("Until a specific time")
            }

            if showsUntil {
                UntilEditor { date in
                    wake.start(until: date)
                    withAnimation(.spring(duration: 0.3)) { showsUntil = false }
                }
                .transition(.opacity)
            }
        }
    }

    /// Apagado, se marca la duración que usará la taza (salvo si se está eligiendo una hora).
    private func emphasis(minutes: Int) -> PanelButtonStyle.Emphasis {
        if wake.session?.preset == minutes { return .prominent }
        return !wake.isActive && !showsUntil && preferences.lastDuration == minutes ? .suggested : .normal
    }

    private var untilEmphasis: PanelButtonStyle.Emphasis {
        if let session = wake.session, session.preset == nil { return .prominent }
        return showsUntil ? .suggested : .normal
    }

    private func chip(
        _ emphasis: PanelButtonStyle.Emphasis, action: @escaping () -> Void, @ViewBuilder label: () -> some View
    ) -> some View {
        Button(action: action) {
            label()
                .font(.callout.weight(.medium))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PanelButtonStyle(emphasis: emphasis, mode: wake.mode))
        .accessibilityAddTraits(emphasis == .prominent ? .isSelected : [])
    }
}

/// Elige una hora y dice cuánto falta (o que ya es mañana) antes de activar.
private struct UntilEditor: View {
    @Environment(WakeController.self) private var wake
    var start: (Date) -> Void

    @State private var time = WakeController.suggestedEnd(after: .now)

    var body: some View {
        HStack(spacing: 10) {
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.stepperField)

            TimelineView(.everyMinute) { _ in
                Text(distance)
                    .font(.caption)
                    .foregroundStyle(.softLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 0)

            Button { start(time) } label: {
                Text("Start")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 12)
            }
            .buttonStyle(PanelButtonStyle(emphasis: .prominent, mode: wake.mode, height: 26, cornerRadius: 8))
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .card(cornerRadius: 12)
    }

    /// «Durante 1 h 6 min» o «Mañana, 14 h 20 min».
    private var distance: String {
        let now = Date.now
        let end = WakeController.nextOccurrence(of: time, after: now)
        let duration = Format.duration(minutes: Int((end.timeIntervalSince(now) / 60).rounded(.up)))
        return Calendar.current.isDate(end, inSameDayAs: now)
            ? String(localized: "For \(duration)")
            : String(localized: "Tomorrow, \(duration)")
    }
}
