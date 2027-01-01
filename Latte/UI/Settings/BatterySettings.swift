import SwiftUI

struct BatterySettings: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                SettingsHeader(pane: .battery, text: "When the battery drops below the threshold, Latte lets your Mac sleep and lets you know. If you turn it back on manually, Latte respects your choice.")
                Toggle("Turn off on low battery", isOn: $preferences.lowBatteryEnabled)
            }

            Section {
                LabeledContent("Threshold") {
                    HStack {
                        Slider(value: Binding(
                            get: { Double(preferences.lowBatteryThreshold) },
                            set: { preferences.lowBatteryThreshold = Int($0) }
                        ), in: 5...50, step: 5)
                        .frame(width: 180)
                        .accessibilityLabel("Threshold")
                        Text(preferences.lowBatteryThreshold.formatted(.percent))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                .disabled(!preferences.lowBatteryEnabled)
                LabeledContent("Current status", value: status)
            }
        }
        .formStyle(.grouped)
    }

    private var status: String {
        guard let status = wake.battery.status else { return String(localized: "This Mac has no battery") }
        let source = status.isCharging
            ? String(localized: "charging")
            : (status.isOnAC ? String(localized: "plugged in") : String(localized: "on battery"))
        return "\(status.level.formatted(.percent)) · \(source)"
    }
}
