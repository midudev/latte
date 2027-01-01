import SwiftUI

struct ShortcutSettings: View {
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                LabeledContent("Turn on or off") {
                    ShortcutRecorder(combo: $preferences.hotKey)
                }
                Toggle("Show an onscreen indicator when using the shortcut", isOn: $preferences.showHUD)
            } footer: {
                Text("Works in any app, without accessibility permissions.")
            }
        }
        .formStyle(.grouped)
    }
}
