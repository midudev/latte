import SwiftUI

/// Opciones rápidas del modo OLED dentro del panel.
struct OLEDCard: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle("Screen saver")
                Spacer()
                Button {
                    wake.screenSaver.start()
                } label: {
                    Label("Start now", systemImage: "play.fill")
                        .font(.caption.weight(.medium))
                        .labelIconToTitleSpacing(5)
                        .padding(.horizontal, 10)
                }
                .buttonStyle(PanelButtonStyle(mode: .screenSaver, height: 22, cornerRadius: 11))
                .help("Start screen saver now")
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Starts")
                    Spacer()
                    Picker("Start after", selection: $preferences.oledDelay) {
                        ForEach(Preferences.oledDelayOptions, id: \.self) { seconds in
                            Text(OLEDCopy.delayLabel(seconds, system: wake.systemScreenSaverDelay)).tag(seconds)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .controlSize(.small)
                }

                if wake.screenSaverNeverStarts {
                    Label {
                        Text("The macOS screen saver is set to “Never”. Choose a time above.")
                            .foregroundStyle(.softLabel)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .font(.caption)
                }

                Divider()

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Let the display turn off")
                        Text(preferences.oledKeepDisplayOn
                             ? "The screen saver stays visible"
                             : "After the screen saver, ideal for OLED")
                            .font(.caption)
                            .foregroundStyle(.softLabel)
                            .contentTransition(.opacity)
                    }
                    Spacer(minLength: 0)
                    Toggle("Let the display turn off", isOn: $preferences.oledLetsDisplayTurnOff)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(WakeMode.screenSaver.tint)
                }
            }
            .font(.callout)
            .padding(12)
            .card()
        }
    }
}

extension Preferences {
    /// `oledKeepDisplayOn` en positivo: así lo recomendado para OLED es tenerlo activado.
    var oledLetsDisplayTurnOff: Bool {
        get { !oledKeepDisplayOn }
        set { oledKeepDisplayOn = !newValue }
    }
}

enum OLEDCopy {
    static func delayLabel(_ seconds: Int, system: Int?) -> String {
        guard seconds == 0 else { return String(localized: "After \(Format.delay(seconds: seconds))") }
        switch system {
        case .some(0): return String(localized: "Same as macOS (never)")
        case .some(let value): return String(localized: "Same as macOS (\(Format.delay(seconds: value)))")
        case .none: return String(localized: "Same as macOS")
        }
    }
}
