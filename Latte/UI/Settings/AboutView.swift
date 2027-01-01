import SwiftUI

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return String(localized: "Version \(short) (\(build))")
    }

    var body: some View {
        Form {
            Section {
                feature("sun.max.fill", WakeMode.display.colors, "Display on",
                        "The classic: no sleep, no screen saver, and the display stays on.")
                feature("sparkles.tv.fill", WakeMode.screenSaver.colors, "OLED mode",
                        "Your Mac stays awake, but the screen saver and display sleep work as usual.")
                feature("timer", [.pink, .red], "Timed sessions",
                        "Presets, “Until…”, +15 min, and a countdown in the menu bar.")
                feature("wand.and.stars", SettingsPane.battery.colors, "Automatic",
                        "Turns on with your apps and pauses on low battery.")
                feature("command", SettingsPane.shortcut.colors, "Global shortcut",
                        "Turn it on from any app, with an onscreen indicator.")
            } header: {
                VStack(spacing: 4) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 88, height: 88)
                    Text(verbatim: "Latte")
                        .font(.title.weight(.semibold))
                    Text("Keep your Mac awake, in style.")
                        .font(.body)
                    Text(version)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
            } footer: {
                Text("Made with coffee and SwiftUI.")
                    .frame(maxWidth: .infinity)
            }
        }
        .formStyle(.grouped)
    }

    private func feature(_ symbol: String, _ colors: [Color], _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(title)
            Text(text)
        } icon: {
            SettingsIcon(symbol: symbol, colors: colors, size: 26)
        }
    }
}
