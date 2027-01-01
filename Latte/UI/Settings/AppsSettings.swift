import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AppsSettings: View {
    @Environment(WakeController.self) private var wake
    @Environment(Preferences.self) private var preferences

    /// Buscarlas consulta a Launch Services: solo al aparecer y al cambiar la lista.
    @State private var suggestions: [TriggerApp] = []

    var body: some View {
        Form {
            Section {
                SettingsHeader(pane: .apps, text: "Add apps like Keynote, Zoom, or Final Cut, and Latte turns on automatically while they’re open.")
            }

            Section {
                if preferences.triggerApps.isEmpty {
                    Text("No apps yet").foregroundStyle(.secondary)
                }
                ForEach(preferences.triggerApps) { app in
                    row(for: app)
                }
                HStack {
                    Button("Add app…", action: chooseApp)
                    Spacer()
                    if !suggestions.isEmpty {
                        suggestionsMenu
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
        .formStyle(.grouped)
    }

    private func row(for app: TriggerApp) -> some View {
        LabeledContent {
            if wake.triggers.running.contains(app) {
                Text("Open")
            }
            Button {
                preferences.triggerApps.removeAll { $0.id == app.id }
            } label: {
                Label("Remove \(app.name)", systemImage: "minus.circle.fill")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Remove \(app.name)")
        } label: {
            Label {
                Text(app.name)
            } icon: {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                    .resizable()
                    .frame(width: 24, height: 24)
            }
        }
    }

    private var suggestionsMenu: some View {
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
