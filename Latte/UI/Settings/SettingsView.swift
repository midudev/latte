import Observation
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, oled, automation, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .oled: String(localized: "OLED mode")
        case .automation: String(localized: "Automation")
        case .about: String(localized: "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .oled: "sparkles.tv.fill"
        case .automation: "wand.and.stars"
        case .about: "cup.and.saucer.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .general: [Color(white: 0.62), Color(white: 0.45)]
        case .oled: WakeMode.screenSaver.colors
        case .automation: [Color(red: 0.36, green: 0.83, blue: 0.55), Color(red: 0.13, green: 0.62, blue: 0.40)]
        case .about: WakeMode.display.colors
        }
    }
}

@Observable
final class SettingsNavigation {
    var selection: SettingsPane = .general
}

struct SettingsView: View {
    @Environment(SettingsNavigation.self) private var navigation

    var body: some View {
        @Bindable var navigation = navigation

        NavigationSplitView {
            List(SettingsPane.allCases, selection: Binding($navigation.selection)) { pane in
                Label {
                    Text(pane.title)
                } icon: {
                    SettingsIcon(symbol: pane.symbol, colors: pane.colors, size: 22)
                }
                .tag(pane)
            }
            .frame(minWidth: 200)
            .navigationSplitViewColumnWidth(min: 200, ideal: 210, max: 260)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch navigation.selection {
                case .general: GeneralSettings()
                case .oled: OLEDSettings()
                case .automation: AutomationSettings()
                case .about: AboutView()
                }
            }
        }
        .frame(minWidth: 700, minHeight: 520)
    }
}
