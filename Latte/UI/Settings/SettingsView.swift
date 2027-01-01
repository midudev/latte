import SwiftUI

struct SettingsView: View {
    @Environment(SettingsNavigation.self) private var navigation

    var body: some View {
        NavigationSplitView {
            SettingsSidebar()
                // Sin el mínimo explícito, la columna se queda más estrecha y corta los nombres.
                .frame(minWidth: 215)
                .navigationSplitViewColumnWidth(215)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            switch navigation.selection {
            case .general: GeneralSettings()
            case .menuBar: MenuBarSettings()
            case .shortcut: ShortcutSettings()
            case .oled: OLEDSettings()
            case .apps: AppsSettings()
            case .claude: ClaudeSettings()
            case .battery: BatterySettings()
            case .about: AboutView()
            }
        }
        .frame(width: 720)
        .frame(minHeight: 480)
    }
}

/// Apartados agrupados por tema y, al buscar, solo los que contienen lo buscado.
private struct SettingsSidebar: View {
    @Environment(SettingsNavigation.self) private var navigation

    @State private var query = ""

    var body: some View {
        @Bindable var navigation = navigation
        let matches = SettingsPane.matches(query)

        // Las secciones y filas son las mismas al buscar: si se cambiaran por otra lista, se
        // perdería la selección y los ajustes saltarían de apartado.
        List(selection: Binding($navigation.selection)) {
            section(.general, .menuBar, .shortcut, .oled, in: matches)
            section(title: "Automation", .apps, .claude, .battery, in: matches)
            section(.about, in: matches)
        }
        .overlay {
            if matches.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Search")
        // Abre el primer resultado al escribir, salvo que el apartado a la vista ya sea uno.
        .onChange(of: query) {
            let panes = SettingsPane.matches(query).map(\.pane)
            if let first = panes.first, !panes.contains(navigation.selection) { navigation.selection = first }
        }
    }

    @ViewBuilder
    private func section(
        title: LocalizedStringKey? = nil, _ panes: SettingsPane..., in matches: [SettingsPane.Match]
    ) -> some View {
        let visible = matches.filter { panes.contains($0.pane) }
        if !visible.isEmpty {
            Section {
                ForEach(visible) { match in
                    SettingsRow(pane: match.pane, contents: match.contents).tag(match.pane)
                }
            } header: {
                if let title { Text(title) }
            }
        }
    }
}

private struct SettingsRow: View {
    var pane: SettingsPane
    var contents: [String]

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(pane.title)
                ForEach(contents, id: \.self) { text in
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        } icon: {
            SettingsIcon(symbol: pane.symbol, colors: pane.colors, size: 22)
        }
    }
}
