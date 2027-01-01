import SwiftUI

struct OLEDSettings: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                SettingsHeader(pane: .oled, text: "Your Mac keeps working while the display rests or turns off, so you avoid burn-in on OLED panels.")
                Toggle("Use OLED mode", isOn: Binding(
                    get: { preferences.mode == .screenSaver },
                    set: { preferences.mode = $0 ? .screenSaver : .display }
                ))
            }

            Section {
                Picker("Start screen saver", selection: $preferences.oledDelay) {
                    ForEach(Preferences.oledDelayOptions, id: \.self) { seconds in
                        Text(OLEDCopy.delayLabel(seconds, system: wake.systemScreenSaverDelay)).tag(seconds)
                    }
                }
                Toggle(isOn: $preferences.oledLetsDisplayTurnOff) {
                    Text("Let the display turn off")
                    Text("Best for OLED. Turn it off for ambient or clock screen savers.")
                }
                LabeledContent("Try the screen saver") {
                    Button("Start now") { wake.screenSaver.start() }
                }
            } header: {
                Text("Screen saver")
            } footer: {
                Text(behaviourSummary)
            }

            Section {
                LabeledContent("System screen saver", value: systemDelayText)
                HStack {
                    Spacer()
                    Button("Choose screen saver…") { SystemSettings.openScreenSaver() }
                    Button("Lock Screen…") { SystemSettings.openLockScreen() }
                }
            } header: {
                Text("macOS settings")
            } footer: {
                Text("If macOS asks for your password after the screen saver, it still will with Latte: your Mac stays awake, but your session stays protected.")
            }
        }
        .formStyle(.grouped)
    }

    private var systemDelayText: String {
        switch wake.systemScreenSaverDelay {
        case .some(0): String(localized: "Never")
        case .some(let seconds): String(localized: "After \(Format.delay(seconds: seconds)) of inactivity")
        case .none: String(localized: "Unknown")
        }
    }

    private var behaviourSummary: String {
        let delay = preferences.oledDelay
        switch (delay > 0, preferences.oledKeepDisplayOn) {
        case (false, false):
            return String(localized: "macOS decides when the screen saver starts and when the display turns off. Latte only prevents sleep.")
        case (true, false):
            return String(localized: "Latte starts the screen saver after \(Format.delay(seconds: delay)) of inactivity; then macOS can turn off the display. Your Mac never sleeps.")
        case (false, true):
            return String(localized: "Latte starts the screen saver on the same schedule as macOS and keeps the display on while it’s showing.")
        case (true, true):
            return String(localized: "Latte starts the screen saver after \(Format.delay(seconds: delay)) of inactivity and keeps the display on while it’s showing.")
        }
    }
}
