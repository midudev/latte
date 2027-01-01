import SwiftUI

extension WakeMode {
    /// Degradado del modo: mandarina para la pantalla encendida (el mismo que el fondo
    /// del icono, en Latte/AppIcon.icon/icon.json), índigo profundo para el modo OLED.
    nonisolated var colors: [Color] {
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

/// Texto secundario del panel. `.secondary` y `.tertiary` se vuelven translúcidos sobre el
/// vidrio y apenas se leen con un fondo oscuro o con mucho color; este gris es fijo.
struct SoftLabelStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorSchemeContrast == .increased ? .primary : .primary.opacity(0.68)
    }
}

extension ShapeStyle where Self == SoftLabelStyle {
    static var softLabel: SoftLabelStyle { SoftLabelStyle() }
}

/// Color del modo para trazos y símbolos pequeños: el tono claro del degradado sobre fondo
/// oscuro y el intenso sobre fondo claro, para que siempre contraste.
struct ModeAccentStyle: ShapeStyle {
    var mode: WakeMode

    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? mode.colors[0] : mode.colors[1]
    }
}

extension WakeMode {
    var accent: ModeAccentStyle { ModeAccentStyle(mode: self) }
}

/// Botón del panel: relleno plano, porque el panel ya es de vidrio y vidrio sobre vidrio
/// resta contraste. Todos miden lo mismo, lleven texto o símbolo.
struct PanelButtonStyle: ButtonStyle {
    enum Emphasis {
        case normal
        /// Lo que se usará si no se elige otra cosa: contorno del color del modo.
        case suggested
        /// Opción en curso o acción principal: relleno con el color del modo.
        case prominent
    }

    var emphasis: Emphasis = .normal
    var mode: WakeMode
    var height: CGFloat = 30
    var cornerRadius: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View {
        PanelButtonBody(style: self, configuration: configuration)
    }
}

private struct PanelButtonBody: View {
    var style: PanelButtonStyle
    var configuration: ButtonStyleConfiguration

    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
        let isProminent = style.emphasis == .prominent

        configuration.label
            .foregroundStyle(isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(height: style.height)
            .background {
                if isProminent {
                    shape.fill(style.mode.tint)
                    shape.fill(.white.opacity(highlight))
                } else {
                    shape.fill(Color.primary.opacity(0.08 + highlight))
                }
            }
            .overlay {
                if style.emphasis == .suggested {
                    shape.strokeBorder(style.mode.accent, lineWidth: 1.5)
                }
            }
            .contentShape([.interaction, .focusEffect], shape)
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovering)
    }

    private var highlight: Double {
        configuration.isPressed ? 0.16 : (isHovering ? 0.08 : 0)
    }
}

/// Título de una sección del panel.
struct SectionTitle: View {
    var title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.softLabel)
            .accessibilityAddTraits(.isHeader)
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
                    .fill(tint?.opacity(0.18) ?? Color.primary.opacity(0.06))
            }
    }
}

extension View {
    func card(tint: Color? = nil, cornerRadius: CGFloat = 16) -> some View {
        modifier(CardBackground(tint: tint, cornerRadius: cornerRadius))
    }
}
