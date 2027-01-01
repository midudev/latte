import SwiftUI

struct ClaudeSettings: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                SettingsHeader(pane: .claude, text: "Keeps your Mac awake while Claude works and for \(ClaudePolicy.graceMinutes) minutes after it finishes, just in case.")
                Toggle("Detect when Claude is working", isOn: $preferences.claudeWatch)
                    .onChange(of: preferences.claudeWatch) { _, enabled in
                        if enabled { Task { await Notifier.shared.requestAuthorization() } }
                    }
            }

            Section {
                Picker("When Claude starts working", selection: $preferences.claudeAutoStart) {
                    Text("Ask me").tag(false)
                    Text("Keep awake automatically").tag(true)
                }
                .disabled(!preferences.claudeWatch)
                if preferences.claudeWatch {
                    LabeledContent("Current status", value: status)
                }
            } footer: {
                Text("Counts Claude Code in the terminal, your editor, or the Claude app, and replies in the Claude app. Just having Claude open doesn’t count.")
            }
        }
        .formStyle(.grouped)
    }

    private var status: String {
        switch wake.claude.working {
        case .code: String(localized: "Claude Code is working")
        case .app: String(localized: "Claude is answering")
        case nil: String(localized: "Claude is idle")
        }
    }
}
