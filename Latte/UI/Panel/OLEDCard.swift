import SwiftUI

/// Opciones rápidas del modo OLED dentro del panel.
struct OLEDCard: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Screen saver", systemImage: "sparkles.tv")
                    .font(.callout.weight(.semibold))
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

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Keep display on")
                        .font(.callout)
                    Text(preferences.oledKeepDisplayOn
                         ? "The screen saver stays visible"
                         : "Then it turns off, ideal for OLED")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 0)
                Toggle("Keep display on", isOn: $preferences.oledKeepDisplayOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(WakeMode.screenSaver.tint)
            }

            if wake.screenSaverNeverStarts {
                Label("The macOS screen saver is set to “Never”. Choose a time above.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Button {
                wake.screenSaver.start()
            } label: {
                Label("Start screen saver now", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
        .padding(14)
        .card(tint: WakeMode.screenSaver.tint, cornerRadius: 16)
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
