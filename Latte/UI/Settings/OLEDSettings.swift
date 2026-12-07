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
                Picker("Iniciar el salvapantallas", selection: $preferences.oledDelay) {
                    ForEach(Preferences.oledDelayOptions, id: \.self) { seconds in
                        Text(OLEDCopy.delayLabel(seconds, system: wake.systemScreenSaverDelay)).tag(seconds)
                    }
                }
                Toggle(isOn: $preferences.oledKeepDisplayOn) {
                    Text("Mantener la pantalla encendida")
                    Text("Para salvapantallas tipo «ambiente» o reloj. Desactivado, la pantalla se apaga cuando lo diga macOS: lo mejor para un panel OLED.")
                }
            } header: {
                Text("Salvapantallas")
            } footer: {
                Text(behaviourSummary)
            }

            Section("Ajustes de macOS") {
                LabeledContent("Salvapantallas del sistema") {
                    Text(systemDelayText).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Pantalla bloqueada…") { SystemSettings.openLockScreen() }
                    Button("Elegir salvapantallas…") { SystemSettings.openScreenSaver() }
                    Spacer()
                    Button {
                        wake.screenSaver.start()
                    } label: {
                        Label("Probar ahora", systemImage: "play.fill")
                    }
                    .buttonStyle(.glassProminent)
                    .tint(WakeMode.screenSaver.tint)
                }
            }

            Section {
                Button("Usar el modo OLED por defecto") { preferences.mode = .screenSaver }
                    .disabled(preferences.mode == .screenSaver)
            } footer: {
                Text("Si macOS pide contraseña al salir del salvapantallas, también lo hará con Latte: el Mac sigue despierto, pero la sesión queda protegida.")
            }
        }
        .formStyle(.grouped)
    }

    private var systemDelayText: String {
        switch wake.systemScreenSaverDelay {
        case .some(0): "Nunca"
        case .some(let seconds): "Tras \(Format.delay(seconds: seconds)) de inactividad"
        case .none: "Desconocido"
        }
    }

    private var behaviourSummary: String {
        let delay = preferences.oledDelay
        switch (delay > 0, preferences.oledKeepDisplayOn) {
        case (false, false):
            return "macOS decide cuándo empieza el salvapantallas y cuándo se apaga la pantalla. Latte solo impide el reposo."
        case (true, false):
            return "Latte inicia el salvapantallas tras \(Format.delay(seconds: delay)) sin actividad; después macOS puede apagar la pantalla. El Mac nunca entra en reposo."
        case (false, true):
            return "Latte inicia el salvapantallas con el mismo tiempo que macOS y mantiene la pantalla encendida mientras se muestra."
        case (true, true):
            return "Latte inicia el salvapantallas tras \(Format.delay(seconds: delay)) sin actividad y mantiene la pantalla encendida mientras se muestra."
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
                Text("Salvapantallas sí, reposo no")
                    .font(.title3.weight(.semibold))
                Text("El Mac sigue trabajando (descargas, compilaciones, renders, música…) mientras la pantalla descansa con el salvapantallas o se apaga. Así evitas marcas en paneles OLED sin que nada se detenga.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
    }
}
