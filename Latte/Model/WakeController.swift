import AppKit
import Observation

/// Cerebro de Latte: decide cuándo mantener el Mac despierto y con qué aserciones.
///
/// - Modo `display`: aserción de pantalla + sistema → ni reposo ni salvapantallas.
/// - Modo `screenSaver` (OLED): solo aserción de sistema → el Mac no duerme, pero
///   el salvapantallas y el apagado de pantalla siguen funcionando. Si el usuario
///   elige un tiempo propio, Latte retiene la pantalla hasta ese momento, lanza el
///   salvapantallas y la suelta para que pueda apagarse.
@Observable
final class WakeController {
    struct Session: Equatable {
        let start: Date
        var end: Date?
        /// Minutos del preset elegido (0 = sin límite); `nil` si se eligió una hora concreta.
        var preset: Int?
    }

    enum EndReason {
        case expired
        case lowBattery(Int)
    }

    let preferences: Preferences
    let screenSaver = ScreenSaverController()
    let battery = BatteryMonitor()
    let triggers = AppTriggerMonitor()

    /// Sesión manual en curso.
    private(set) var session: Session?
    /// Reloj interno; avanza cada segundo mientras Latte está activo.
    private(set) var now = Date()
    /// La última sesión se cortó por batería baja.
    private(set) var pausedForBattery = false
    /// Apps disparadoras que el usuario ha desactivado a mano (hasta que se cierren).
    private(set) var suppressedTriggers: Set<String> = []
    /// Segundos de inactividad tras los que macOS lanza el salvapantallas (0 = nunca).
    private(set) var systemScreenSaverDelay: Int?

    @ObservationIgnored var onSessionEnded: ((EndReason) -> Void)?

    /// Hay una cuenta atrás en pantalla (el panel abierto): el reloj avanza cada segundo.
    /// Con el panel cerrado Latte solo se despierta cuando algo cambia de verdad.
    @ObservationIgnored var showsLiveClock = false {
        didSet {
            guard showsLiveClock != oldValue else { return }
            now = Date()
            scheduleTick()
        }
    }

    @ObservationIgnored private var displayAssertion: PowerAssertion?
    @ObservationIgnored private var systemAssertion: PowerAssertion?
    @ObservationIgnored private var ticker: Timer?
    /// Evita que App Nap retrase el reloj mientras hay una sesión.
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var saverArmed = true
    @ObservationIgnored private var batteryWasLow = false
    @ObservationIgnored private var observers: [AnyObject] = []
    @ObservationIgnored private var wakeToken: NSObjectProtocol?

    init(preferences: Preferences) {
        self.preferences = preferences
        systemScreenSaverDelay = ScreenSaverController.systemDelay()
        batteryWasLow = isBatteryLow
        triggers.watched = preferences.triggerApps

        observers = [
            Observer({ [preferences] in preferences.triggerApps }) { [weak self] apps in
                self?.triggers.watched = apps
            },
            Observer({ [triggers] in triggers.running.map(\.bundleID) }) { [weak self] ids in
                guard let self else { return }
                suppressedTriggers.formIntersection(ids)
                applyPower()
            },
            Observer({ [battery] in battery.status }) { [weak self] _ in
                self?.batteryChanged()
            },
            Observer({ [preferences] in preferences.lowBatteryEnabled }) { [battery] enabled in
                battery.isMonitoring = enabled
            },
            Observer({ [screenSaver] in
                [screenSaver.isRunning, screenSaver.isScreenLocked, screenSaver.areDisplaysAsleep]
            }) { [weak self] _ in
                self?.applyPower()
            },
            Observer({ [preferences] in
                [preferences.mode.rawValue, "\(preferences.oledKeepDisplayOn)", "\(preferences.oledDelay)",
                 "\(preferences.lowBatteryEnabled)", "\(preferences.lowBatteryThreshold)",
                 "\(preferences.showTimeInMenuBar)"]
            }) { [weak self] _ in
                self?.saverArmed = true
                self?.applyPower()
            },
        ]

        wakeToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    // MARK: - Estado derivado

    var mode: WakeMode { preferences.mode }

    /// Apps disparadoras abiertas que no han sido desactivadas a mano.
    var automaticApps: [TriggerApp] {
        triggers.running.filter { !suppressedTriggers.contains($0.bundleID) }
    }

    /// Activo porque hay una app disparadora abierta (sin sesión manual).
    var isAutomatic: Bool {
        session == nil && !automaticApps.isEmpty && !isBatteryLow
    }

    var isActive: Bool { session != nil || isAutomatic }

    var remaining: TimeInterval? {
        guard let end = session?.end else { return nil }
        return max(0, end.timeIntervalSince(now))
    }

    /// Fracción de tiempo que queda (1 = recién empezada).
    var progress: Double {
        guard let session, let end = session.end else { return 1 }
        let total = end.timeIntervalSince(session.start)
        guard total > 0 else { return 0 }
        return min(1, max(0, end.timeIntervalSince(now) / total))
    }

    var isBatteryLow: Bool {
        guard preferences.lowBatteryEnabled, let status = battery.status else { return false }
        return !status.isOnAC && status.level <= preferences.lowBatteryThreshold
    }

    /// Tras cuántos segundos de inactividad lanza Latte el salvapantallas (`nil` = lo hace macOS).
    var screenSaverTriggerDelay: Int? {
        guard mode == .screenSaver else { return nil }
        if preferences.oledDelay > 0 { return preferences.oledDelay }
        if preferences.oledKeepDisplayOn {
            // Con la pantalla retenida macOS no lo lanzará: lo hacemos nosotros con su mismo tiempo.
            let system = systemScreenSaverDelay ?? 0
            return system > 0 ? system : 300
        }
        return nil
    }

    /// El salvapantallas de macOS está en "Nunca" y Latte no lo va a lanzar.
    var screenSaverNeverStarts: Bool {
        mode == .screenSaver && screenSaverTriggerDelay == nil && systemScreenSaverDelay == 0
    }

    // MARK: - Acciones

    func toggle() {
        if isActive {
            deactivate()
        } else {
            start(minutes: preferences.lastDuration)
        }
    }

    /// Activa una sesión de `minutes` minutos (0 = sin límite).
    func start(minutes: Int) {
        preferences.lastDuration = minutes
        now = Date()
        session = Session(
            start: now,
            end: minutes > 0 ? now.addingTimeInterval(TimeInterval(minutes * 60)) : nil,
            preset: minutes
        )
        pausedForBattery = false
        applyPower()
    }

    /// Activa hasta una hora concreta (si ya ha pasado hoy, mañana).
    func start(until date: Date) {
        now = Date()
        var end = date
        while end <= now { end = end.addingTimeInterval(86_400) }
        session = Session(start: now, end: end, preset: nil)
        pausedForBattery = false
        applyPower()
    }

    func deactivate() {
        session = nil
        // Si había apps disparadoras abiertas, respetamos la decisión hasta que se cierren.
        suppressedTriggers.formUnion(triggers.running.map(\.bundleID))
        applyPower()
    }

    func extend(minutes: Int) {
        guard var session, let end = session.end else { return }
        session.end = max(end, Date()).addingTimeInterval(TimeInterval(minutes * 60))
        session.preset = nil
        self.session = session
        scheduleTick()
    }

    /// Relee ajustes del sistema y batería (al abrir el panel, por ejemplo).
    func refreshEnvironment() {
        systemScreenSaverDelay = ScreenSaverController.systemDelay()
        battery.refresh()
        triggers.refresh()
        now = Date()
    }

    // MARK: - Energía

    private func applyPower() {
        let active = isActive
        let wantsDisplay = active && needsDisplayAssertion

        if active, systemAssertion == nil {
            systemAssertion = PowerAssertion(.preventSystemSleep, reason: "Latte mantiene el Mac despierto")
        } else if !active {
            systemAssertion?.release()
            systemAssertion = nil
        }

        if wantsDisplay, displayAssertion == nil {
            displayAssertion = PowerAssertion(.preventDisplaySleep, reason: "Latte mantiene la pantalla encendida")
        } else if !wantsDisplay {
            displayAssertion?.release()
            displayAssertion = nil
        }

        if !active { saverArmed = true }
        scheduleTick()
    }

    private var needsDisplayAssertion: Bool {
        switch mode {
        case .display:
            return true
        case .screenSaver:
            if preferences.oledKeepDisplayOn { return true }
            // Tiempo propio: retenemos la pantalla hasta lanzar el salvapantallas;
            // después la soltamos para que macOS pueda apagarla.
            if preferences.oledDelay > 0 { return !screenSaver.isRunning }
            return false
        }
    }

    private func batteryChanged() {
        let low = isBatteryLow
        defer { batteryWasLow = low }
        if low, !batteryWasLow, session != nil {
            session = nil
            pausedForBattery = true
            onSessionEnded?(.lowBattery(battery.status?.level ?? 0))
        } else if !low {
            pausedForBattery = false
        }
        applyPower()
    }

    // MARK: - Reloj

    /// Programa el siguiente despertar justo cuando hace falta: fin de la sesión, cambio
    /// del minuto en la barra de menús o momento de lanzar el salvapantallas. Sin nada
    /// pendiente no hay temporizador y App Nap puede dormir a Latte.
    private func scheduleTick() {
        ticker?.invalidate()
        ticker = nil

        guard let interval = nextTickInterval() else {
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
            return
        }

        // Evita que App Nap retrase un despertar que tiene hora (fin de sesión, salvapantallas).
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep,
                reason: "Sesión de Latte en curso"
            )
        }
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // Margen amplio para que macOS agrupe el despertar con otros cuando no corre prisa.
        timer.tolerance = interval >= 10 ? min(2, interval * 0.1) : 0.1
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func nextTickInterval() -> TimeInterval? {
        guard isActive else { return nil }
        var next = TimeInterval.infinity

        if showsLiveClock { next = 1 }

        if let end = session?.end {
            let remaining = max(0, end.timeIntervalSinceNow)
            next = min(next, remaining + 0.05)
            if preferences.showTimeInMenuBar {
                // `Format.compact` cambia al cruzar cada minuto (y cada segundo en el último).
                let toNextMinute = remaining.truncatingRemainder(dividingBy: 60)
                next = min(next, remaining <= 60 ? 1 : (toNextMinute < 0.05 ? 60 : toNextMinute) + 0.05)
            }
        }

        // Con la pantalla apagada o bloqueada no hay nada que vigilar: los avisos de
        // encendido y desbloqueo vuelven a programar el reloj.
        if let delay = screenSaverTriggerDelay, !screenSaver.isScreenLocked, !screenSaver.areDisplaysAsleep {
            if screenSaver.isRunning {
                // Respaldo por si se pierde el aviso de que el salvapantallas ha terminado.
                next = min(next, 30)
            } else {
                let idle = ScreenSaverController.userIdleTime()
                let untilTrigger = TimeInterval(delay) - idle
                // Ya lanzado y sin actividad del usuario: miramos de vez en cuando para rearmar.
                next = min(next, saverArmed ? max(1, untilTrigger) : 10)
            }
        }

        return next.isFinite ? next : nil
    }

    private func tick() {
        now = Date()
        if let end = session?.end, now >= end {
            session = nil
            applyPower()
            onSessionEnded?(.expired)
            return
        }
        checkScreenSaverTrigger()
        scheduleTick()
    }

    private func checkScreenSaverTrigger() {
        guard isActive, mode == .screenSaver else { return }
        if preferences.oledKeepDisplayOn, preferences.oledDelay == 0 {
            let delay = ScreenSaverController.systemDelay()
            if delay != systemScreenSaverDelay { systemScreenSaverDelay = delay }
        }
        guard let delay = screenSaverTriggerDelay else { return }

        if screenSaver.isRunning {
            // Corrige el estado si nos perdimos el aviso de fin.
            screenSaver.sync()
            return
        }
        guard !screenSaver.isScreenLocked, !screenSaver.areDisplaysAsleep else { return }

        let idle = ScreenSaverController.userIdleTime()
        if idle < TimeInterval(delay) - 0.5 {
            saverArmed = true
        } else if saverArmed {
            saverArmed = false
            screenSaver.sync()
            if !screenSaver.isRunning { screenSaver.start() }
        }
    }
}
