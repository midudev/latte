import SwiftUI

/// Botón principal: una taza de vidrio rodeada por un anillo con el tiempo restante.
struct PowerDial: View {
    @Environment(WakeController.self) private var wake

    private let diameter: CGFloat = 156
    private let ringWidth: CGFloat = 7

    var body: some View {
        let isActive = wake.isActive
        let mode = wake.mode

        Button {
            wake.toggle()
        } label: {
            ZStack {
                ring(isActive: isActive, mode: mode)

                VStack(spacing: 6) {
                    CupSymbol(isActive: isActive, mode: mode, size: 42)
                        .foregroundStyle(isActive ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                        .frame(height: 50)

                    Text(centerText)
                        .font(.system(size: wake.remaining == nil ? 14 : 20, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isActive ? AnyShapeStyle(.white.opacity(0.95)) : AnyShapeStyle(.secondary))
                        // Fundido simple: la transición `.numericText` reserva ~30 MB más.
                        .contentTransition(.opacity)
                }
                .frame(width: diameter - 34, height: diameter - 34)
                .glassEffect(
                    isActive ? .regular.tint(mode.tint).interactive() : .regular.interactive(),
                    in: .circle
                )
            }
            .frame(width: diameter, height: diameter)
            .contentShape(.circle)
        }
        .buttonStyle(DialPressStyle())
        .accessibilityLabel(isActive ? "Turn Latte off" : "Turn Latte on")
        .accessibilityValue(centerText)
        .help(isActive ? "Let your Mac sleep" : "Keep your Mac awake")
    }

    private var centerText: String {
        guard wake.isActive else { return String(localized: "Turn on") }
        if let remaining = wake.remaining { return Format.countdown(remaining) }
        if let name = wake.claudeName { return name }
        return wake.isAutomatic ? String(localized: "Automatic") : String(localized: "No limit")
    }

    @ViewBuilder
    private func ring(isActive: Bool, mode: WakeMode) -> some View {
        Circle()
            .stroke(.quaternary, lineWidth: ringWidth)
            .padding(ringWidth / 2)

        if isActive {
            // Estático a propósito: se redibuja solo cuando cambia el progreso (una vez por
            // segundo con el panel abierto), nunca en bucle.
            Circle()
                .trim(from: 0, to: wake.progress)
                .stroke(
                    AngularGradient(colors: mode.colors + [mode.colors[0]], center: .center),
                    style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(ringWidth / 2)
                .shadow(color: mode.tint.opacity(0.55), radius: 6)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
    }
}

private struct DialPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}
