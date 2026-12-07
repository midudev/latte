import SwiftUI

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return String(localized: "Version \(short) (\(build))")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 112, height: 112)
                        .shadow(color: WakeMode.display.tint.opacity(0.35), radius: 18, y: 8)
                    Text(verbatim: "Latte")
                        .font(.largeTitle.weight(.bold))
                    Text(version)
                        .foregroundStyle(.secondary)
                    Text("Keep your Mac awake, in style.")
                        .font(.title3)
                }
                .padding(.top, 24)

                VStack(alignment: .leading, spacing: 14) {
                    feature("sun.max.fill", WakeMode.display.colors, "Display on",
                            "The classic: no sleep, no screen saver, and the display stays on.")
                    feature("sparkles.tv.fill", WakeMode.screenSaver.colors, "OLED mode",
                            "Your Mac stays awake, but the screen saver and display sleep work as usual.")
                    feature("timer", [.pink, .red], "Timed sessions",
                            "Presets, “Until…”, +15 min, and a countdown in the menu bar.")
                    feature("wand.and.stars", SettingsPane.automation.colors, "Automatic",
                            "Turns on with your apps and pauses on low battery.")
                    feature("command", [.blue, .indigo], "Global shortcut",
                            "Turn it on from any app, with an onscreen indicator.")
                }
                .padding(20)
                .card(cornerRadius: 18)
                .frame(maxWidth: 460)

                Text("Made with coffee and SwiftUI.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func feature(_ symbol: String, _ colors: [Color], _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            SettingsIcon(symbol: symbol, colors: colors, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
