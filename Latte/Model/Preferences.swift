import Foundation
import Observation

/// Ajustes de Latte, persistidos en `UserDefaults`.
@Observable
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults

    /// Modo con el que se mantiene despierto el Mac.
    var mode: WakeMode { didSet { defaults.set(mode.rawValue, forKey: Key.mode) } }
    /// Última duración elegida, en minutos (0 = sin límite). La usa el botón principal.
    var lastDuration: Int { didSet { defaults.set(lastDuration, forKey: Key.lastDuration) } }

    var activateOnLaunch: Bool { didSet { defaults.set(activateOnLaunch, forKey: Key.activateOnLaunch) } }
    var showTimeInMenuBar: Bool { didSet { defaults.set(showTimeInMenuBar, forKey: Key.showTimeInMenuBar) } }
    var clickAction: ClickAction { didSet { defaults.set(clickAction.rawValue, forKey: Key.clickAction) } }
    var notifyOnEnd: Bool { didSet { defaults.set(notifyOnEnd, forKey: Key.notifyOnEnd) } }
    var showHUD: Bool { didSet { defaults.set(showHUD, forKey: Key.showHUD) } }

    /// Segundos de inactividad tras los que Latte inicia el salvapantallas en modo OLED.
    /// 0 = usar el tiempo configurado en macOS.
    var oledDelay: Int { didSet { defaults.set(oledDelay, forKey: Key.oledDelay) } }
    /// En modo OLED, mantener la pantalla encendida mientras corre el salvapantallas.
    var oledKeepDisplayOn: Bool { didSet { defaults.set(oledKeepDisplayOn, forKey: Key.oledKeepDisplayOn) } }

    var hotKey: HotKeyCombo? { didSet { save(hotKey, forKey: Key.hotKey) } }
    var triggerApps: [TriggerApp] { didSet { save(triggerApps, forKey: Key.triggerApps) } }

    var lowBatteryEnabled: Bool { didSet { defaults.set(lowBatteryEnabled, forKey: Key.lowBatteryEnabled) } }
    var lowBatteryThreshold: Int { didSet { defaults.set(lowBatteryThreshold, forKey: Key.lowBatteryThreshold) } }

    /// Vigilar si Claude (Code o la app) está trabajando.
    var claudeWatch: Bool { didSet { defaults.set(claudeWatch, forKey: Key.claudeWatch) } }
    /// Al empezar a trabajar Claude: activar Latte sin preguntar (`false` = preguntar).
    var claudeAutoStart: Bool { didSet { defaults.set(claudeAutoStart, forKey: Key.claudeAutoStart) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.mode: WakeMode.display.rawValue,
            Key.lastDuration: 0,
            Key.activateOnLaunch: false,
            Key.showTimeInMenuBar: true,
            Key.clickAction: ClickAction.openPanel.rawValue,
            Key.notifyOnEnd: false,
            Key.showHUD: true,
            Key.oledDelay: 0,
            Key.oledKeepDisplayOn: false,
            Key.lowBatteryEnabled: true,
            Key.lowBatteryThreshold: 20,
            Key.claudeWatch: false,
            Key.claudeAutoStart: false,
        ])

        mode = WakeMode(rawValue: defaults.string(forKey: Key.mode) ?? "") ?? .display
        lastDuration = defaults.integer(forKey: Key.lastDuration)
        activateOnLaunch = defaults.bool(forKey: Key.activateOnLaunch)
        showTimeInMenuBar = defaults.bool(forKey: Key.showTimeInMenuBar)
        clickAction = ClickAction(rawValue: defaults.string(forKey: Key.clickAction) ?? "") ?? .openPanel
        notifyOnEnd = defaults.bool(forKey: Key.notifyOnEnd)
        showHUD = defaults.bool(forKey: Key.showHUD)
        oledDelay = defaults.integer(forKey: Key.oledDelay)
        oledKeepDisplayOn = defaults.bool(forKey: Key.oledKeepDisplayOn)
        lowBatteryEnabled = defaults.bool(forKey: Key.lowBatteryEnabled)
        lowBatteryThreshold = defaults.integer(forKey: Key.lowBatteryThreshold)
        claudeWatch = defaults.bool(forKey: Key.claudeWatch)
        claudeAutoStart = defaults.bool(forKey: Key.claudeAutoStart)
        triggerApps = Self.load([TriggerApp].self, from: defaults, key: Key.triggerApps) ?? []
        // Sin valor guardado → atajo por defecto. Guardado como `null` → sin atajo.
        if defaults.object(forKey: Key.hotKey) == nil {
            hotKey = .default
        } else {
            hotKey = Self.load(HotKeyCombo?.self, from: defaults, key: Key.hotKey) ?? nil
        }
    }

    /// Duraciones rápidas de una sesión (minutos). 0 = sin límite.
    static let durationOptions = [0, 15, 30, 60, 120, 240, 480]

    /// Presets de inicio del salvapantallas (segundos). 0 = el de macOS.
    static let oledDelayOptions = [0, 30, 60, 120, 300, 600, 900, 1800]

    // MARK: - Persistencia

    private enum Key {
        static let mode = "mode"
        static let lastDuration = "lastDuration"
        static let activateOnLaunch = "activateOnLaunch"
        static let showTimeInMenuBar = "showTimeInMenuBar"
        static let clickAction = "clickAction"
        static let notifyOnEnd = "notifyOnEnd"
        static let showHUD = "showHUD"
        static let oledDelay = "oledDelay"
        static let oledKeepDisplayOn = "oledKeepDisplayOn"
        static let hotKey = "hotKey"
        static let triggerApps = "triggerApps"
        static let lowBatteryEnabled = "lowBatteryEnabled"
        static let lowBatteryThreshold = "lowBatteryThreshold"
        static let claudeWatch = "claudeWatch"
        static let claudeAutoStart = "claudeAutoStart"
    }

    private func save<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, from defaults: UserDefaults, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
