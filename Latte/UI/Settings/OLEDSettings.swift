import SwiftUI

struct OLEDSettings: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                OLEDHero()
                    .listRowInsets(EdgeInsets())
            }

            Section {
                Picker("Start screen saver", selection: $preferences.oledDelay) {
                    ForEach(Preferences.oledDelayOptions, id: \.self) { seconds in
                        Text(OLEDCopy.delayLabel(seconds, system: wake.systemScreenSaverDelay)).tag(seconds)
                    }
                }
                Toggle(isOn: $preferences.oledKeepDisplayOn) {
                    Text("Keep display on")
                    Text("For ambient or clock screen savers. When this is off, macOS turns off the display as usual, which is best for an OLED panel.")
                }
            } header: {
                Text("Screen saver")
            } footer: {
                Text(behaviourSummary)
            }

            Section("macOS settings") {
                LabeledContent("System screen saver") {
                    Text(systemDelayText).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Lock Screen…") { SystemSettings.openLockScreen() }
                    Button("Choose screen saver…") { SystemSettings.openScreenSaver() }
                    Spacer()
                    Button {
                        wake.screenSaver.start()
                    } label: {
                        Label("Try now", systemImage: "play.fill")
                    }
                    .buttonStyle(.glassProminent)
                    .tint(WakeMode.screenSaver.tint)
                }
            }

            Section {
                Button("Use OLED mode by default") { preferences.mode = .screenSaver }
                    .disabled(preferences.mode == .screenSaver)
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

/// Ilustración: un monitor OLED negro con estrellas y un Mac que sigue despierto.
private struct OLEDHero: View {
    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.black)
                    .frame(width: 124, height: 80)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(.white.opacity(0.15), lineWidth: 1)
                    }
                // Estrellas fijas con formas simples: un `Canvas` arranca el renderizador
                // Metal de SwiftUI y reserva ~200 MB de memoria gráfica.
                ZStack(alignment: .topLeading) {
                    ForEach(0..<18, id: \.self) { index in
                        let seed = Double(index) * 12.9898
                        let diameter: CGFloat = index % 4 == 0 ? 3.2 : 2
                        Circle()
                            .fill(.white.opacity(0.25 + 0.75 * (sin(seed * 3.1) * 0.5 + 0.5)))
                            .frame(width: diameter, height: diameter)
                            .offset(x: (sin(seed) * 0.5 + 0.5) * 110, y: (cos(seed * 1.7) * 0.5 + 0.5) * 66)
                    }
                }
                .frame(width: 112, height: 68, alignment: .topLeading)
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(WakeMode.screenSaver.gradient)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Screen saver, no sleep")
                    .font(.title3.weight(.semibold))
                Text("Your Mac keeps working (downloads, builds, renders, music…) while the display rests with the screen saver or turns off. You avoid burn-in on OLED panels without stopping anything.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
    }
}
