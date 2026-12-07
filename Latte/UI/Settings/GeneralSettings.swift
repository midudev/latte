import SwiftUI

struct GeneralSettings: View {
    @Environment(Preferences.self) private var preferences

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchNeedsApproval = LaunchAtLogin.requiresApproval
    @State private var launchError: String?

    private static let durations = [0, 15, 30, 60, 120, 240, 480]

    /// Presets más el valor actual, por si no es uno de ellos.
    private var durationOptions: [Int] {
        Self.durations.contains(preferences.lastDuration)
            ? Self.durations
            : (Self.durations + [preferences.lastDuration]).sorted()
    }

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                Toggle("Abrir Latte al iniciar sesión", isOn: Binding(
                    get: { launchAtLogin },
                    set: setLaunchAtLogin
                ))
                Toggle("Activar al abrir Latte", isOn: $preferences.activateOnLaunch)
                Picker("Duración del botón principal", selection: $preferences.lastDuration) {
                    ForEach(durationOptions, id: \.self) { minutes in
                        Text(minutes == 0 ? "Sin límite" : Format.duration(minutes: minutes)).tag(minutes)
                    }
                }
            } header: {
                Text("Inicio")
            } footer: {
                if launchNeedsApproval {
                    HStack {
                        Text("macOS necesita que lo apruebes en Ítems de inicio.")
                        Button("Abrir Ajustes del Sistema") { LaunchAtLogin.openSystemSettings() }
                            .buttonStyle(.link)
                    }
                } else if let launchError {
                    Text(launchError).foregroundStyle(.red)
                }
            }

            Section("Barra de menús") {
                Picker("Al hacer clic en el icono", selection: $preferences.clickAction) {
                    ForEach(ClickAction.allCases) { action in
                        Text(action.title).tag(action)
                    }
                }
                LabeledContent("Clic derecho o ⌥ + clic") {
                    Text(preferences.clickAction == .openPanel ? "Activar o desactivar" : "Mostrar el panel")
                        .foregroundStyle(.secondary)
                }
                Toggle("Mostrar el tiempo restante junto al icono", isOn: $preferences.showTimeInMenuBar)
            }

            Section {
                LabeledContent("Activar o desactivar") {
                    ShortcutRecorder(combo: $preferences.hotKey)
                }
                Toggle("Mostrar un aviso en pantalla al usar el atajo", isOn: $preferences.showHUD)
            } header: {
                Text("Atajo de teclado global")
            } footer: {
                Text("Funciona desde cualquier app, sin permisos de accesibilidad.")
            }

            Section("Notificaciones") {
                Toggle("Avisar cuando termine una sesión", isOn: Binding(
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
            launchError = "No se pudo cambiar: \(error.localizedDescription)"
        }
        refreshLaunchState()
    }

    private func refreshLaunchState() {
        launchAtLogin = LaunchAtLogin.isEnabled || LaunchAtLogin.requiresApproval
        launchNeedsApproval = LaunchAtLogin.requiresApproval
    }
}
