import SwiftUI

extension WakeMode {
    /// Degradado del modo: mandarina para la pantalla encendida (el mismo que el fondo
    /// del icono, en Latte/AppIcon.icon/icon.json), índigo profundo para el modo OLED.
    var colors: [Color] {
        switch self {
        case .display: [Color(.displayP3, red: 1.00, green: 0.667, blue: 0.20), Color(.displayP3, red: 1.00, green: 0.353, blue: 0.122)]
        case .screenSaver: [Color(red: 0.66, green: 0.62, blue: 1.00), Color(red: 0.38, green: 0.29, blue: 0.90)]
        }
    }

    var tint: Color { colors[1] }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Símbolo de la taza cuando Latte está activo en este modo.
    var activeSymbol: String {
        switch self {
        case .display: "cup.and.heat.waves.fill"
        case .screenSaver: "cup.and.saucer.fill"
        }
    }
}

/// La taza de Latte con su animación de vapor (o destellos en modo OLED).
struct CupSymbol: View {
    var isActive: Bool
    var mode: WakeMode
    var size: CGFloat

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Sin efectos de símbolo: tanto los continuos como la transición con la que
            // SwiftUI anima un cambio de símbolo arrancan su renderizador Metal (~250 MB de
            // memoria gráfica). Al cambiar, la imagen se sustituye por otra con un fundido.
            let symbol = isActive ? mode.activeSymbol : "cup.and.saucer"
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .id(symbol)
                .transition(.opacity)

            if isActive, mode == .screenSaver {
                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .offset(x: size * 0.12, y: -size * 0.32)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
}

/// Icono cuadrado de color para las filas de ajustes, al estilo de Ajustes del Sistema.
struct SettingsIcon: View {
    var symbol: String
    var colors: [Color]
    var size: CGFloat = 22

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        shape
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                // Brillo superior y borde fino, como los iconos de Ajustes del Sistema.
                shape.fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center))
                shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.5)
            }
            .overlay {
                // Cada símbolo cabe en la misma caja interior, con aire alrededor,
                // sea cuadrado (engranaje) o apaisado (taza, pantalla).
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.18), radius: 0.5, y: 0.5)
                    .frame(width: size * 0.6, height: size * 0.6)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
    }
}

/// Tarjeta de contenido (no es un control: relleno sutil en lugar de vidrio).
struct CardBackground: ViewModifier {
    var tint: Color? = nil
    var cornerRadius: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(tint.map { AnyShapeStyle($0.opacity(0.14)) } ?? AnyShapeStyle(.quaternary.opacity(0.6)))
            }
    }
}

extension View {
    func card(tint: Color? = nil, cornerRadius: CGFloat = 16) -> some View {
        modifier(CardBackground(tint: tint, cornerRadius: cornerRadius))
    }
}
