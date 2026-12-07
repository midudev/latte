import Foundation

/// Cómo mantiene Latte el Mac despierto.
nonisolated enum WakeMode: String, CaseIterable, Codable, Identifiable, Sendable {
    /// Caffeine clásico: la pantalla no se apaga y el salvapantallas no arranca.
    case display
    /// Modo OLED: el Mac no entra en reposo, pero el salvapantallas y el apagado
    /// de pantalla funcionan con normalidad.
    case screenSaver

    var id: String { rawValue }

    var title: String {
        switch self {
        case .display: "Pantalla encendida"
        case .screenSaver: "Modo OLED"
        }
    }

    var subtitle: String {
        switch self {
        case .display: "Sin salvapantallas ni reposo"
        case .screenSaver: "Salvapantallas sí, reposo no"
        }
    }

    var symbol: String {
        switch self {
        case .display: "sun.max.fill"
        case .screenSaver: "sparkles.tv.fill"
        }
    }
}

/// Qué hace un clic izquierdo en el icono de la barra de menús.
nonisolated enum ClickAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case openPanel
    case toggle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openPanel: "Mostrar el panel"
        case .toggle: "Activar o desactivar"
        }
    }
}

/// Una app que mantiene el Mac despierto mientras está abierta.
nonisolated struct TriggerApp: Codable, Hashable, Identifiable, Sendable {
    var bundleID: String
    var name: String
    var path: String

    var id: String { bundleID }
}

/// Atajo de teclado global (códigos de Carbon).
nonisolated struct HotKeyCombo: Codable, Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32
    var display: String

    /// ⌃⌥⌘L
    static let `default` = HotKeyCombo(keyCode: 37, modifiers: 4096 | 2048 | 256, display: "⌃⌥⌘L")
}

/// Estado de la batería interna.
nonisolated struct BatteryStatus: Equatable, Sendable {
    var level: Int
    var isOnAC: Bool
    var isCharging: Bool
}

/// Formatos de tiempo usados en la interfaz.
nonisolated enum Format {
    /// 1:05:09 · 04:59
    static func countdown(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.up)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%02d:%02d", m, s)
    }

    /// Versión corta para la barra de menús: 2h 05m · 23m · 40s
    static func compact(_ interval: TimeInterval) -> String {
        if interval < 60 { return "\(max(0, Int(interval.rounded(.up))))s" }
        let minutes = Int((interval / 60).rounded(.up))
        if minutes < 60 { return "\(minutes)m" }
        return String(format: "%dh %02dm", minutes / 60, minutes % 60)
    }

    /// 15 min · 1 h · 1 h 30 min
    static func duration(minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    /// 30 s · 1 min · 1 min 30 s
    static func delay(seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        let m = seconds / 60, s = seconds % 60
        return s == 0 ? "\(m) min" : "\(m) min \(s) s"
    }
}
