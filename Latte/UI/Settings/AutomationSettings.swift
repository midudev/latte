import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Cada sección es una vista propia: así solo se recalcula la que lee el dato que cambia (y
/// mover el umbral de batería no vuelve a buscar apps e iconos).
struct AutomationSettings: View {
    var body: some View {
        Form {
            TriggerAppsSection()
            ClaudeSection()
            BatterySection()
        }
        .formStyle(.grouped)
    }
}

private struct TriggerAppsSection: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    /// Buscarlas consulta a Launch Services: solo al aparecer y al cambiar la lista.
    @State private var suggestions: [TriggerApp] = []

    var body: some View {
        Section {
            if preferences.triggerApps.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "app.dashed")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                    Text("Add apps like Keynote, Zoom, or Final Cut, and Latte turns on automatically while they’re open.")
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
                        Text("Open")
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
                    .help("Remove \(app.name)")
                }
            }

            HStack {
                Button {
                    chooseApp()
                } label: {
                    Label("Add app…", systemImage: "plus")
                }
                Spacer()
                if !suggestions.isEmpty {
                    Menu("Suggestions") {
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
            .onChange(of: preferences.triggerApps, initial: true) { _, apps in
                suggestions = AppTriggerMonitor.suggestions(excluding: apps)
            }
        } header: {
            Text("Keep awake while these apps are open")
        } footer: {
            Text("Uses the mode selected in the panel. If you turn Latte off manually, it waits until you quit those apps before turning on automatically again.")
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose an app")
        panel.prompt = String(localized: "Add")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        let existing = Set(preferences.triggerApps.map(\.bundleID))
        let apps = panel.urls.compactMap(AppTriggerMonitor.app(at:)).filter { !existing.contains($0.bundleID) }
        preferences.triggerApps.append(contentsOf: apps)
    }
}

private struct ClaudeSection: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Section {
            Toggle("Detect when Claude is working", isOn: $preferences.claudeWatch)
                .onChange(of: preferences.claudeWatch) { _, enabled in
                    if enabled { Task { await Notifier.shared.requestAuthorization() } }
                }
            if preferences.claudeWatch {
                Picker("When Claude starts working", selection: $preferences.claudeAutoStart) {
                    Text("Ask me").tag(false)
                    Text("Keep awake automatically").tag(true)
                }
                LabeledContent("Current status") {
                    Text(claudeStatusText).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Claude")
        } footer: {
            Text("Only counts while Claude is actually working, not just open: Claude Code in the terminal, your editor or the Claude app, and replies in the Claude app. Latte keeps your Mac awake until Claude finishes, plus \(ClaudePolicy.graceMinutes) minutes just in case.")
        }
    }

    private var claudeStatusText: String {
        switch wake.claude.working {
        case .code: String(localized: "Claude Code is working")
        case .app: String(localized: "Claude is answering")
        case nil: String(localized: "Claude is idle")
        }
    }
}

private struct BatterySection: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences

        Section {
            Toggle("Turn off on low battery", isOn: $preferences.lowBatteryEnabled)
            if preferences.lowBatteryEnabled {
                LabeledContent("Threshold") {
                    HStack {
                        Slider(value: Binding(
                            get: { Double(preferences.lowBatteryThreshold) },
                            set: { preferences.lowBatteryThreshold = Int($0) }
                        ), in: 5...50, step: 5)
                        .frame(width: 180)
                        Text(preferences.lowBatteryThreshold.formatted(.percent))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            LabeledContent("Current status") {
                Text(batteryText).foregroundStyle(.secondary)
            }
        } header: {
            Text("Battery")
        } footer: {
            Text("When the battery drops below the threshold, Latte lets your Mac sleep and lets you know. If you turn it back on manually, Latte respects your choice.")
        }
    }

    private var batteryText: String {
        guard let status = wake.battery.status else { return String(localized: "This Mac has no battery") }
        let source = status.isCharging
            ? String(localized: "charging")
            : (status.isOnAC ? String(localized: "plugged in") : String(localized: "on battery"))
        return "\(status.level.formatted(.percent)) · \(source)"
    }
}
