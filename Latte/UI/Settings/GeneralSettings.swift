import SwiftUI

struct GeneralSettings: View {
    @Environment(Preferences.self) private var preferences

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchNeedsApproval = LaunchAtLogin.requiresApproval
    @State private var launchError: String?

    private static let durations = [0, 15, 30, 60, 120, 240, 480]

    /// Presets más el valor actual, por si no es uno de ellos.
    private var durationOptions: [Int] {
        Self.durations.contains(preferences.lastDuration)
            ? Self.durations
            : (Self.durations + [preferences.lastDuration]).sorted()
    }

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                Toggle("Open Latte at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: setLaunchAtLogin
                ))
                Toggle("Turn on when Latte opens", isOn: $preferences.activateOnLaunch)
                Picker("Main button duration", selection: $preferences.lastDuration) {
                    ForEach(durationOptions, id: \.self) { minutes in
                        Text(minutes == 0 ? String(localized: "No limit") : Format.duration(minutes: minutes)).tag(minutes)
                    }
                }
            } header: {
                Text("Startup")
            } footer: {
                if launchNeedsApproval {
                    HStack {
                        Text("macOS needs your approval in Login Items.")
                        Button("Open System Settings") { LaunchAtLogin.openSystemSettings() }
                            .buttonStyle(.link)
                    }
                } else if let launchError {
                    Text(launchError).foregroundStyle(.red)
                }
            }

            Section("Menu bar") {
                Picker("Clicking the icon", selection: $preferences.clickAction) {
                    ForEach(ClickAction.allCases) { action in
                        Text(action.title).tag(action)
                    }
                }
                LabeledContent("Right-click or ⌥-click") {
                    Text(preferences.clickAction == .openPanel ? "Turn on or off" : "Show panel")
                        .foregroundStyle(.secondary)
                }
                Toggle("Show time remaining next to the icon", isOn: $preferences.showTimeInMenuBar)
            }

            Section {
                LabeledContent("Turn on or off") {
                    ShortcutRecorder(combo: $preferences.hotKey)
                }
                Toggle("Show an onscreen indicator when using the shortcut", isOn: $preferences.showHUD)
            } header: {
                Text("Global keyboard shortcut")
            } footer: {
                Text("Works in any app, without accessibility permissions.")
            }

            Section("Notifications") {
                Toggle("Notify me when a session ends", isOn: Binding(
                    get: { preferences.notifyOnEnd },
                    set: { enabled in
                        preferences.notifyOnEnd = enabled
                        if enabled { Task { await Notifier.shared.requestAuthorization() } }
                    }
                ))
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refreshLaunchState)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.set(enabled)
            launchError = nil
        } catch {
            launchError = String(localized: "Couldn’t change this setting: \(error.localizedDescription)")
        }
        refreshLaunchState()
    }

    private func refreshLaunchState() {
        launchAtLogin = LaunchAtLogin.isEnabled || LaunchAtLogin.requiresApproval
        launchNeedsApproval = LaunchAtLogin.requiresApproval
    }
}
