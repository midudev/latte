import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AutomationSettings: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Form {
            Section {
                if preferences.triggerApps.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "app.dashed")
                            .font(.title2)
                            .foregroundStyle(.tertiary)
                        Text("Añade apps como Keynote, Zoom o Final Cut y Latte se activará solo mientras estén abiertas.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                ForEach(preferences.triggerApps) { app in
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                            .resizable()
                            .frame(width: 26, height: 26)
                        Text(app.name)
                        if wake.triggers.running.contains(app) {
                            Text("Abierta")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(.green.opacity(0.18), in: .capsule)
                                .foregroundStyle(.green)
                        }
                        Spacer()
                        Button {
                            preferences.triggerApps.removeAll { $0.id == app.id }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Quitar \(app.name)")
                    }
                }

                HStack {
                    Button {
                        chooseApp()
                    } label: {
                        Label("Añadir app…", systemImage: "plus")
                    }
                    Spacer()
                    let suggestions = AppTriggerMonitor.suggestions(excluding: preferences.triggerApps)
                    if !suggestions.isEmpty {
                        Menu("Sugerencias") {
                            ForEach(suggestions) { app in
                                Button {
                                    preferences.triggerApps.append(app)
                                } label: {
                                    Label {
                                        Text(app.name)
                                    } icon: {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                                    }
                                }
                            }
                        }
                        .fixedSize()
                    }
                }
            } header: {
                Text("Mantener despierto mientras estas apps estén abiertas")
            } footer: {
                Text("Usa el modo seleccionado en el panel. Si desactivas Latte a mano, esperará a que cierres esas apps antes de volver a activarse solo.")
            }

            Section {
                Toggle("Desactivar con batería baja", isOn: $preferences.lowBatteryEnabled)
                if preferences.lowBatteryEnabled {
                    LabeledContent("Umbral") {
                        HStack {
                            Slider(value: Binding(
                                get: { Double(preferences.lowBatteryThreshold) },
                                set: { preferences.lowBatteryThreshold = Int($0) }
                            ), in: 5...50, step: 5)
                            .frame(width: 180)
                            Text("\(preferences.lowBatteryThreshold) %")
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                }
                LabeledContent("Estado actual") {
                    Text(batteryText).foregroundStyle(.secondary)
                }
            } header: {
                Text("Batería")
            } footer: {
                Text("Cuando la batería baje del umbral, Latte deja que el Mac duerma y te avisa. Si vuelves a activarlo a mano, respetará tu decisión.")
            }
        }
        .formStyle(.grouped)
    }

    private var batteryText: String {
        guard let status = wake.battery.status else { return "Este Mac no tiene batería" }
        let source = status.isCharging ? "cargando" : (status.isOnAC ? "conectado a la corriente" : "con batería")
        return "\(status.level) % · \(source)"
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "Elige una app"
        panel.prompt = "Añadir"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        let existing = Set(preferences.triggerApps.map(\.bundleID))
        let apps = panel.urls.compactMap(AppTriggerMonitor.app(at:)).filter { !existing.contains($0.bundleID) }
        preferences.triggerApps.append(contentsOf: apps)
    }
}
