import SwiftUI

/// Selector entre "Pantalla encendida" y "Modo OLED".
struct ModePicker: View {
    @Environment(Preferences.self) private var preferences

    var body: some View {
        HStack(spacing: 10) {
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
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SettingsIcon(symbol: mode.symbol, colors: mode.colors, size: 26)
                    Spacer()
                    // `.id` + fundido en lugar de la transición de símbolo de SwiftUI (Metal, ~250 MB).
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected ? AnyShapeStyle(mode.tint) : AnyShapeStyle(.tertiary))
                        .id(isSelected)
                        .transition(.opacity)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title)
                        .font(.callout.weight(.semibold))
                    Text(mode.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(tint: isSelected ? mode.tint : (isHovering ? Color.primary.opacity(0.35) : nil), cornerRadius: 16)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? mode.tint.opacity(0.8) : .clear, lineWidth: 1.5)
            }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
