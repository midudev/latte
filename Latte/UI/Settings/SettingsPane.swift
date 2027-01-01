import Observation
import SwiftUI

/// Apartados de los ajustes: uno por tema, para que cada uno quepa sin desplazarse.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general, menuBar, shortcut, oled, apps, claude, battery, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .menuBar: String(localized: "Menu bar")
        case .shortcut: String(localized: "Keyboard shortcut")
        case .oled: String(localized: "OLED mode")
        case .apps: String(localized: "Apps")
        case .claude: String(localized: "Claude")
        case .battery: String(localized: "Battery")
        case .about: String(localized: "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .menuBar: "menubar.rectangle"
        case .shortcut: "command"
        case .oled: "sparkles.tv.fill"
        case .apps: "square.grid.2x2.fill"
        case .claude: "sparkle"
        case .battery: "battery.25percent"
        case .about: "cup.and.saucer.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .general: [Color(white: 0.62), Color(white: 0.45)]
        case .menuBar: [Color(red: 0.36, green: 0.68, blue: 1.00), Color(red: 0.05, green: 0.43, blue: 0.95)]
        case .shortcut: [Color(white: 0.42), Color(white: 0.26)]
        case .oled: WakeMode.screenSaver.colors
        case .apps: [Color(red: 0.35, green: 0.80, blue: 0.86), Color(red: 0.08, green: 0.56, blue: 0.68)]
        case .claude: [Color(red: 0.91, green: 0.56, blue: 0.43), Color(red: 0.78, green: 0.38, blue: 0.26)]
        case .battery: [Color(red: 0.36, green: 0.83, blue: 0.55), Color(red: 0.13, green: 0.62, blue: 0.40)]
        case .about: WakeMode.display.colors
        }
    }

    /// Lo que se puede encontrar dentro con el buscador: los mismos textos que muestra.
    private var contents: [String] {
        switch self {
        case .general: [
            String(localized: "Startup"),
            String(localized: "Open Latte at login"),
            String(localized: "Turn on when Latte opens"),
            String(localized: "Main button duration"),
            String(localized: "Notifications"),
            String(localized: "Notify me when a session ends"),
        ]
        case .menuBar: [
            String(localized: "Clicking the icon"),
            String(localized: "Right-click or ⌥-click"),
            String(localized: "Show time remaining next to the icon"),
        ]
        case .shortcut: [
            String(localized: "Turn on or off"),
            String(localized: "Show an onscreen indicator when using the shortcut"),
        ]
        case .oled: [
            String(localized: "Use OLED mode"),
            String(localized: "Start screen saver"),
            String(localized: "Let the display turn off"),
            String(localized: "Try the screen saver"),
            String(localized: "System screen saver"),
        ]
        case .apps: [
            String(localized: "Keep awake while these apps are open"),
        ]
        case .claude: [
            String(localized: "Detect when Claude is working"),
            String(localized: "When Claude starts working"),
        ]
        case .battery: [
            String(localized: "Turn off on low battery"),
            String(localized: "Threshold"),
        ]
        case .about: []
        }
    }

    struct Match: Identifiable {
        var pane: SettingsPane
        /// Ajustes del apartado que coinciden; vacío si solo coincide su nombre.
        var contents: [String]

        var id: SettingsPane { pane }
    }

    /// Apartados que contienen `query`, sin distinguir mayúsculas ni acentos (todos si está vacía).
    static func matches(_ query: String) -> [Match] {
        guard !query.isEmpty else { return allCases.map { Match(pane: $0, contents: []) } }
        return allCases.compactMap { pane in
            let contents = pane.contents.filter { $0.localizedStandardContains(query) }
            guard !contents.isEmpty || pane.title.localizedStandardContains(query) else { return nil }
            return Match(pane: pane, contents: contents)
        }
    }
}

@Observable
final class SettingsNavigation {
    var selection: SettingsPane = .general
}

/// Presenta una función al principio de su apartado, como Wi-Fi o Bluetooth en Ajustes del
/// Sistema: así los ajustes de debajo no necesitan notas largas.
struct SettingsHeader: View {
    var pane: SettingsPane
    var text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SettingsIcon(symbol: pane.symbol, colors: pane.colors, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(pane.title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(text)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}
