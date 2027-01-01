import SwiftUI

struct GeneralSettings: View {
    @Environment(Preferences.self) private var preferences

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchNeedsApproval = LaunchAtLogin.requiresApproval
    @State private var launchError: String?

    /// Presets más el valor actual, por si no es uno de ellos.
    private var durationOptions: [Int] {
        let options = Preferences.durationOptions
        let current = preferences.lastDuration
        return options.contains(current) ? options : (options + [current]).sorted()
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

            Section("Sessions") {
                Picker(selection: $preferences.lastDuration) {
                    ForEach(durationOptions, id: \.self) { minutes in
                        Text(minutes == 0 ? String(localized: "No limit") : Format.duration(minutes: minutes)).tag(minutes)
                    }
                } label: {
                    Text("Main button duration")
                    Text("Also used by the keyboard shortcut and when Latte turns on as it opens.")
                }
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
