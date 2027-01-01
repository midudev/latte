import SwiftUI

struct MenuBarSettings: View {
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                Picker("Clicking the icon", selection: $preferences.clickAction) {
                    ForEach(ClickAction.allCases) { action in
                        Text(action.title).tag(action)
                    }
                }
                LabeledContent("Right-click or ⌥-click") {
                    Text(preferences.clickAction == .openPanel ? "Turn on or off" : "Show panel")
                }
            }

            Section {
                Toggle("Show time remaining next to the icon", isOn: $preferences.showTimeInMenuBar)
            }
        }
        .formStyle(.grouped)
    }
}
