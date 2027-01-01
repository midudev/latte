import SwiftUI

/// Botón principal: una taza de vidrio rodeada por un anillo con el tiempo restante.
struct PowerDial: View {
    @Environment(WakeController.self) private var wake

    @State private var isHovering = false
    /// Recién activado con el puntero encima: se ve la cuenta atrás y no «Desactivar» hasta
    /// que el puntero sale y vuelve a entrar.
    @State private var justActivated = false

    private let diameter: CGFloat = 152
    private let ringWidth: CGFloat = 7

    var body: some View {
        let isActive = wake.isActive
        let mode = wake.mode

        Button {
            justActivated = !isActive
            wake.toggle()
        } label: {
            ZStack {
                ring(isActive: isActive, mode: mode)

                VStack(spacing: 4) {
                    CupSymbol(isActive: isActive, mode: mode, size: 42)
                        .frame(height: 50)

                    Text(offersTurnOff ? String(localized: "Turn off") : stateText)
                        .font(.system(size: showsCountdown ? 20 : 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        // Alto fijo: la taza no se mueve al cambiar el tamaño del texto.
                        .frame(height: 24)
                        // Fundido simple: la transición `.numericText` reserva ~30 MB más.
                        .contentTransition(.opacity)
                }
                .foregroundStyle(isActive ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(width: diameter - 32, height: diameter - 32)
                .glassEffect(
                    isActive ? .regular.tint(mode.tint).interactive() : .regular.interactive(),
                    in: .circle
                )
            }
            .frame(width: diameter, height: diameter)
            .contentShape([.interaction, .focusEffect], .circle)
        }
        .buttonStyle(DialPressStyle())
        .onHover { hovering in
            isHovering = hovering
            if !hovering { justActivated = false }
        }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .accessibilityLabel(isActive ? "Turn Latte off" : "Turn Latte on")
        .accessibilityValue(isActive ? stateText : "")
        .help(isActive ? "Let your Mac sleep" : "Keep your Mac awake")
    }

    /// Con el puntero encima, la taza dice qué hará el clic.
    private var offersTurnOff: Bool { wake.isActive && isHovering && !justActivated }

    private var showsCountdown: Bool { wake.remaining != nil && !offersTurnOff }

    private var stateText: String {
        guard wake.isActive else { return String(localized: "Turn on") }
        if let remaining = wake.remaining { return Format.countdown(remaining) }
        if let name = wake.claudeName { return name }
        return wake.isAutomatic ? String(localized: "Automatic") : String(localized: "No limit")
    }

    @ViewBuilder
    private func ring(isActive: Bool, mode: WakeMode) -> some View {
        Circle()
            .stroke(Color.primary.opacity(0.1), lineWidth: ringWidth)
            .padding(ringWidth / 2)

        // Estático a propósito: se redibuja solo cuando cambia el progreso (una vez por
        // segundo con el panel abierto), nunca en bucle. Apagado, insinúa el color del modo.
        Circle()
            .trim(from: 0, to: isActive ? wake.progress : 1)
            .stroke(
                AngularGradient(colors: mode.colors + [mode.colors[0]], center: .center),
                style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
            .padding(ringWidth / 2)
            .shadow(color: mode.tint.opacity(isActive ? 0.55 : 0), radius: 6)
            .opacity(isActive ? 1 : (isHovering ? 0.75 : 0.35))
    }
}

private struct DialPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}
