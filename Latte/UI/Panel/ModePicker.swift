import SwiftUI

/// Selector entre "Pantalla encendida" y "Modo OLED".
struct ModePicker: View {
    @Environment(Preferences.self) private var preferences

    var body: some View {
        HStack(spacing: 8) {
            ForEach(WakeMode.allCases) { mode in
                ModeCard(mode: mode, isSelected: preferences.mode == mode) {
                    preferences.mode = mode
                }
            }
        }
    }
}

private struct ModeCard: View {
    var mode: WakeMode
    var isSelected: Bool
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    SettingsIcon(symbol: mode.symbol, colors: mode.colors, size: 26)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, mode.tint)
                            .transition(.opacity)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title)
                        .font(.callout.weight(.semibold))
                    Text(mode.subtitle)
                        .font(.caption)
                        .foregroundStyle(.softLabel)
                        .minimumScaleFactor(0.85)
                }
                .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(tint: isSelected ? mode.tint : nil)
            .overlay {
                if isSelected {
                    shape.strokeBorder(mode.accent, lineWidth: 1.5)
                } else if isHovering {
                    shape.fill(Color.primary.opacity(0.06))
                }
            }
            .contentShape([.interaction, .focusEffect], shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
