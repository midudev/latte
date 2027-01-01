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
        case .display: String(localized: "Display on")
        case .screenSaver: String(localized: "OLED mode")
        }
    }

    var subtitle: String {
        switch self {
        case .display: String(localized: "No screen saver or sleep")
        case .screenSaver: String(localized: "Screen saver, no sleep")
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
        case .openPanel: String(localized: "Show panel")
        case .toggle: String(localized: "Turn on or off")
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

    /// Las teclas por separado: «⌃⌥Espacio» → ⌃, ⌥, Espacio.
    var keys: [String] {
        let modifiers = display.prefix { "⌃⌥⇧⌘".contains($0) }
        let key = display.dropFirst(modifiers.count)
        return modifiers.map(String.init) + (key.isEmpty ? [] : [String(key)])
    }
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
        let pattern: Duration.TimeFormatStyle.Pattern = total >= 3600 ? .hourMinuteSecond : .minuteSecond(padMinuteToLength: 2)
        return Duration.seconds(total).formatted(.time(pattern: pattern))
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
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .condensedAbbreviated))
    }

    /// 30 s · 1 min · 1 min 30 s
    static func delay(seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .condensedAbbreviated))
    }
}
