import SwiftUI

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Versión \(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 112, height: 112)
                        .shadow(color: WakeMode.display.tint.opacity(0.35), radius: 18, y: 8)
                    Text("Latte")
                        .font(.largeTitle.weight(.bold))
                    Text(version)
                        .foregroundStyle(.secondary)
                    Text("Mantén tu Mac despierto, con estilo.")
                        .font(.title3)
                }
                .padding(.top, 24)

                VStack(alignment: .leading, spacing: 14) {
                    feature("sun.max.fill", WakeMode.display.colors, "Pantalla encendida",
                            "El clásico: ni reposo, ni salvapantallas, ni pantalla apagada.")
                    feature("sparkles.tv.fill", WakeMode.screenSaver.colors, "Modo OLED",
                            "El Mac no duerme, pero el salvapantallas y la pantalla descansan.")
                    feature("timer", [.pink, .red], "Sesiones con tiempo",
                            "Presets, «hasta las…», +15 min y cuenta atrás en la barra de menús.")
                    feature("wand.and.stars", SettingsPane.automation.colors, "Automático",
                            "Se activa con tus apps y se pausa con batería baja.")
                    feature("command", [.blue, .indigo], "Atajo global",
                            "Actívalo desde cualquier app con un aviso en pantalla.")
                }
                .padding(20)
                .card(cornerRadius: 18)
                .frame(maxWidth: 460)

                Text("Hecho con café y SwiftUI.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func feature(_ symbol: String, _ colors: [Color], _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            SettingsIcon(symbol: symbol, colors: colors, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
