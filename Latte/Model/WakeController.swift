import AppKit
import Observation

/// Cerebro de Latte: decide cuándo mantener el Mac despierto y con qué aserciones.
///
/// - Modo `display`: aserción de pantalla + sistema → ni reposo ni salvapantallas.
/// - Modo `screenSaver` (OLED): solo aserción de sistema → el Mac no duerme, pero
///   el salvapantallas y el apagado de pantalla siguen funcionando. Si el usuario
///   elige un tiempo propio, Latte retiene la pantalla hasta ese momento, lanza el
///   salvapantallas y la suelta para que pueda apagarse.
///
/// Todo lo que toca el sistema (energía, batería, apps, salvapantallas, Claude y la hora)
/// llega por el `init`, así que las pruebas lo sustituyen entero.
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
    let screenSaver: any ScreenSaving
    let battery: any BatteryReading
    let triggers: any AppTriggering
    let claude: any ClaudeActivity

    /// Sesión manual en curso.
    private(set) var session: Session?
    /// Reloj interno; avanza cuando salta el temporizador (cada segundo con el panel abierto).
    private(set) var now: Date
    /// Latte estaba activo y se pausó por batería baja.
    private(set) var pausedForBattery = false
    /// Apps disparadoras que el usuario ha desactivado a mano (hasta que se cierren).
    private(set) var suppressedTriggers: Set<String> = []
    /// Segundos de inactividad tras los que macOS lanza el salvapantallas (0 = nunca).
    private(set) var systemScreenSaverDelay: Int?
    private var claudePolicy = ClaudePolicy()

    /// Pregunta abierta sobre Claude (panel y notificación). Cada vez que la pregunta pasa
    /// a estar pendiente tiene un identificador nuevo: una respuesta a otra anterior no vale.
    private(set) var claudeQuestion: UUID?

    @ObservationIgnored var onSessionEnded: ((EndReason) -> Void)?

    /// El panel está abierto: si hay una cuenta atrás, el reloj avanza cada segundo.
    /// Con el panel cerrado Latte solo se despierta cuando algo cambia de verdad.
    @ObservationIgnored var showsLiveClock = false {
        didSet {
            guard showsLiveClock != oldValue else { return }
            now = clock()
            scheduleTick()
        }
    }

    @ObservationIgnored private let power: any PowerHolding
    /// Hora actual. En pruebas se sustituye por un reloj que avanza a voluntad.
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private lazy var timer = WakeTimer { [weak self] in self?.tick() }
    /// Latte está reteniendo el Mac (lo último que se pidió a `power`).
    @ObservationIgnored private var isHoldingPower = false
    @ObservationIgnored private var saverArmed = true
    @ObservationIgnored private var batteryWasLow = false
    @ObservationIgnored private var observers: [AnyObject] = []
    @ObservationIgnored private var wakeToken: NSObjectProtocol?

    init(
        preferences: Preferences,
        claude: any ClaudeActivity = ClaudeActivityMonitor(),
        battery: any BatteryReading = BatteryMonitor(),
        triggers: any AppTriggering = AppTriggerMonitor(),
        screenSaver: any ScreenSaving = ScreenSaverController(),
        power: any PowerHolding = PowerAssertions(),
        clock: @escaping () -> Date = Date.init
    ) {
        self.preferences = preferences
        self.claude = claude
        self.battery = battery
        self.triggers = triggers
        self.screenSaver = screenSaver
        self.power = power
        self.clock = clock
        now = clock()
        systemScreenSaverDelay = screenSaver.systemDelay()
        batteryWasLow = isBatteryLow
        observe()
    }

    /// Lo que cambia qué retiene Latte o cuándo se despierta.
    private nonisolated struct PowerSettings: Equatable, Sendable {
        var mode: WakeMode
        var oledKeepDisplayOn: Bool
        var oledDelay: Int
        var lowBatteryEnabled: Bool
        var lowBatteryThreshold: Int
        var showTimeInMenuBar: Bool
    }

    private func observe() {
        observers = [
            Observer({ [preferences] in preferences.triggerApps }) { [triggers] apps in
                triggers.watched = apps
            },
            Observer({ [triggers] in triggers.running.map(\.bundleID) }) { [weak self] ids in
                guard let self else { return }
                suppressedTriggers.formIntersection(ids)
                applyPower()
            },
            // Solo se vigila con la detección activada.
            Observer({ [preferences] in preferences.claudeWatch }) { [weak self] watch in
                self?.claudeWatchChanged(watch)
            },
            Observer({ [claude] in claude.working }) { [weak self] source in
                self?.claudeWorkingChanged(source)
            },
            Observer({ [battery] in battery.status }) { [weak self] _ in
                self?.batteryChanged()
            },
            // Se decide por lo que pasa a estar pendiente, no por cuándo empieza Claude:
            // también al arrancar con Claude ya trabajando, al expirar una sesión manual
            // o al recuperar la alimentación.
            Observer({ [weak self] in self?.unattendedClaude }) { [weak self] claude in
                self?.attend(claude)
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
                PowerSettings(
                    mode: preferences.mode,
                    oledKeepDisplayOn: preferences.oledKeepDisplayOn,
                    oledDelay: preferences.oledDelay,
                    lowBatteryEnabled: preferences.lowBatteryEnabled,
                    lowBatteryThreshold: preferences.lowBatteryThreshold,
                    showTimeInMenuBar: preferences.showTimeInMenuBar
                )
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

    /// Activo por Claude (sin batería baja, igual que las apps disparadoras).
    var isClaudeHolding: Bool { claudeHold != nil && !isBatteryLow }

    var isActive: Bool { session != nil || isAutomatic || isClaudeHolding }

    /// Mantener despierto mientras Claude trabaja (y el margen al terminar).
    var claudeHold: ClaudePolicy.Hold? { claudePolicy.hold }

    /// El usuario ha dicho que no (o ha apagado Latte) mientras trabajaba este Claude.
    var claudeDeclined: ClaudePolicy.Decline? { claudePolicy.decline }

    /// «Claude Code» o «Claude» si Latte está activo por Claude (sin sesión manual).
    var claudeName: String? {
        session == nil && isClaudeHolding ? claudeHold?.source.name : nil
    }

    /// Un Claude que trabaja con Latte apagado, y qué hacer con él. Lleva los dos datos, y no
    /// solo si lo hay, para enterarse también de que ahora es otro o de que ya no hay que preguntar.
    private nonisolated struct UnattendedClaude: Equatable, Sendable {
        var source: ClaudeActivityMonitor.Source
        var autoStart: Bool
    }

    /// Claude trabaja, Latte está apagado y el usuario no ha dicho que no. Con batería baja
    /// no cuenta: activar Latte no tendría efecto. Contará al recuperar la alimentación.
    private var unattendedClaude: UnattendedClaude? {
        guard preferences.claudeWatch, let working = claude.working, claudeHold == nil,
              !claudePolicy.isDeclined(working, at: now), !isActive, !isBatteryLow
        else { return nil }
        return UnattendedClaude(source: working, autoStart: preferences.claudeAutoStart)
    }

    /// La cuenta atrás que se muestra: la sesión manual o, sin ella, el margen tras Claude.
    private var countdown: DateInterval? {
        if let session {
            return session.end.map { DateInterval(start: session.start, end: $0) }
        }
        return isClaudeHolding ? claudeHold?.grace : nil
    }

    var remaining: TimeInterval? {
        countdown.map { max(0, $0.end.timeIntervalSince(now)) }
    }

    /// Fracción de tiempo que queda (1 = recién empezada).
    var progress: Double {
        guard let countdown else { return 1 }
        guard countdown.duration > 0 else { return 0 }
        return min(1, max(0, countdown.end.timeIntervalSince(now) / countdown.duration))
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
        let start = clock()
        begin(Session(
            start: start,
            end: minutes > 0 ? start.addingTimeInterval(TimeInterval(minutes * 60)) : nil,
            preset: minutes
        ))
    }

    /// Activa hasta la próxima vez que el reloj marque la hora y los minutos de `date`.
    func start(until date: Date) {
        let start = clock()
        begin(Session(start: start, end: Self.nextOccurrence(of: date, after: start), preset: nil))
    }

    private func begin(_ session: Session) {
        now = session.start
        self.session = session
        updateClaude { $0.release() }
        pausedForBattery = false
        applyPower()
    }

    /// Con el calendario y no sumando 24 horas: el día del cambio de hora tiene 23 o 25.
    static func nextOccurrence(of time: Date, after now: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(
            after: now,
            matching: calendar.dateComponents([.hour, .minute], from: time),
            matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(86_400)
    }

    /// Hora que se propone al elegir «Hasta…»: dentro de una hora, al siguiente cuarto en punto.
    static func suggestedEnd(after now: Date, calendar: Calendar = .current) -> Date {
        let quarter: TimeInterval = 15 * 60
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let quarters = (now.timeIntervalSince(hour) / quarter).rounded(.up)
        return hour.addingTimeInterval(3600 + quarters * quarter)
    }

    func deactivate() {
        session = nil
        // Si Claude sigue trabajando, no volvemos a preguntar por él hasta que termine
        // (o caduque el «no»).
        declineClaude()
        updateClaude { $0.release() }
        // Si había apps disparadoras abiertas, respetamos la decisión hasta que se cierren.
        suppressedTriggers.formUnion(triggers.running.map(\.bundleID))
        applyPower()
    }

    func extend(minutes: Int) {
        let interval = TimeInterval(minutes * 60)
        if session == nil {
            updateClaude { $0.extendGrace(by: interval, at: clock()) }
        } else if let end = session?.end {
            session?.end = max(end, clock()).addingTimeInterval(interval)
            session?.preset = nil
        }
        scheduleTick()
    }

    // MARK: - Claude

    /// Mantiene el Mac despierto hasta que Claude termine, más el margen. Sustituye a la
    /// sesión manual. Si Claude acaba de terminar, no hay nada que esperar.
    func keepAwakeForClaude() {
        guard let working = claude.working else { return }
        now = clock()
        session = nil
        updateClaude {
            $0.keepAwake(for: working)
            $0.forgetDecline()
        }
        pausedForBattery = false
        applyPower()
    }

    /// Respuesta «Mantener despierto» desde la notificación: solo si su pregunta sigue abierta.
    /// Así una respuesta tardía no sustituye una sesión iniciada después.
    func answerClaudeQuestion(_ question: UUID) {
        guard question == claudeQuestion else { return }
        keepAwakeForClaude()
    }

    /// «Ahora no»: no volver a preguntar por el Claude que trabaja ahora hasta que termine
    /// (si se pregunta, como mucho durante el margen). Otro Claude que empiece sí cuenta.
    func declineClaude() {
        now = clock()
        let until = preferences.claudeAutoStart ? nil : now.addingTimeInterval(ClaudePolicy.grace)
        updateClaude { $0.decline(claude.working, until: until) }
        scheduleTick()
    }

    private func claudeWatchChanged(_ watch: Bool) {
        claude.isMonitoring = watch
        guard !watch else { return }
        now = clock()
        updateClaude { $0.stopWatching(at: now) }
        applyPower()
    }

    private func claudeWorkingChanged(_ source: ClaudeActivityMonitor.Source?) {
        now = clock()
        updateClaude { $0.workingChanged(to: source, isWatching: preferences.claudeWatch, at: now) }
        applyPower()
    }

    /// Claude ha pasado a trabajar sin que Latte esté activo: en automático se activa;
    /// si no, se abre una pregunta (una sola, aunque cambie de Claude). Al dejar de estarlo,
    /// la pregunta se cierra.
    private func attend(_ claude: UnattendedClaude?) {
        guard let claude else {
            claudeQuestion = nil
            return
        }
        if claude.autoStart {
            now = clock()
            updateClaude { $0.keepAwake(for: claude.source) }
            applyPower()
        } else if claudeQuestion == nil {
            claudeQuestion = UUID()
        }
    }

    /// Cambia la política y solo avisa a los observadores si el resultado es distinto.
    @discardableResult
    private func updateClaude<Result>(_ change: (inout ClaudePolicy) -> Result) -> Result {
        var policy = claudePolicy
        let result = change(&policy)
        if policy != claudePolicy { claudePolicy = policy }
        return result
    }

    /// Relee ajustes del sistema y batería (al abrir el panel, por ejemplo).
    func refreshEnvironment() {
        systemScreenSaverDelay = screenSaver.systemDelay()
        battery.refresh()
        triggers.refresh()
        now = clock()
    }

    // MARK: - Energía

    private func applyPower() {
        discardGraceExpiredWhilePaused()
        isHoldingPower = isActive
        power.hold(system: isHoldingPower, display: isHoldingPower && needsDisplayAssertion)
        if !isHoldingPower { saverArmed = true }
        scheduleTick()
    }

    /// El margen ha vencido con Latte en pausa por batería baja: se olvida sin avisar, para
    /// que no se reactive un instante ni anuncie el final al recuperar la alimentación.
    private func discardGraceExpiredWhilePaused() {
        guard !isHoldingPower else { return }
        updateClaude { _ = $0.expireGrace(at: clock()) }
    }

    private var needsDisplayAssertion: Bool {
        switch mode {
        case .display:
            return true
        case .screenSaver:
            // Bloqueada y sin salvapantallas, Latte no puede lanzarlo: suelta la pantalla para
            // que lo haga macOS o la apague, en vez de dejar el bloqueo fijo en el OLED.
            if screenSaver.isScreenLocked, !screenSaver.isRunning { return false }
            if preferences.oledKeepDisplayOn { return true }
            // Tiempo propio: retenemos la pantalla hasta lanzar el salvapantallas;
            // después la soltamos para que macOS pueda apagarla.
            return preferences.oledDelay > 0 && !screenSaver.isRunning
        }
    }

    private func batteryChanged() {
        let low = isBatteryLow
        defer { batteryWasLow = low }
        // Con cualquier motivo para estar activo: sesión manual, apps o Claude.
        if low, !batteryWasLow, isHoldingPower {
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
    /// pendiente no hay temporizador.
    private func scheduleTick() {
        timer.schedule(in: nextTickInterval())
    }

    private func nextTickInterval() -> TimeInterval? {
        let now = clock()
        var next = TimeInterval.infinity
        func wake(at date: Date) { next = min(next, max(0, date.timeIntervalSince(now)) + 0.05) }

        // Al caducar el «no» hay que volver a mirar a Claude, aunque Latte esté apagado.
        if let until = claudeDeclined?.until { wake(at: until) }

        if isActive {
            if let end = claudeHold?.graceEnd { wake(at: end) }
            if let end = countdown?.end {
                wake(at: end)
                let remaining = max(0, end.timeIntervalSince(now))
                if showsLiveClock {
                    next = min(next, 1)
                } else if preferences.showTimeInMenuBar {
                    // `Format.compact` cambia al cruzar cada minuto (y cada segundo en el último).
                    let toNextMinute = remaining.truncatingRemainder(dividingBy: 60)
                    next = min(next, remaining <= 60 ? 1 : (toNextMinute < 0.05 ? 60 : toNextMinute) + 0.05)
                }
            }
            if let check = nextScreenSaverCheck() { next = min(next, check) }
        }

        return next.isFinite ? next : nil
    }

    /// Lo llama el temporizador al llegar la hora prevista; las pruebas, tras avanzar el reloj.
    func tick() {
        now = clock()
        updateClaude { $0.expireDecline(at: now) }
        discardGraceExpiredWhilePaused()
        var expired = updateClaude { $0.expireGrace(at: now) }
        if let end = session?.end, now >= end {
            session = nil
            expired = true
        }
        if expired {
            // En automático, si Claude sigue trabajando, Latte pasa a estar activo por él
            // ahora mismo: así no se avisa de que el Mac puede dormir para reactivarse después.
            if let claude = unattendedClaude, claude.autoStart { attend(claude) }
            applyPower()
            // Solo avisamos si de verdad el Mac ya puede dormir.
            if !isActive { onSessionEnded?(.expired) }
            return
        }
        checkScreenSaverTrigger()
        scheduleTick()
    }

    // MARK: - Salvapantallas

    /// Cuándo volver a mirar si toca lanzar el salvapantallas (`nil` = no hay que vigilar).
    private func nextScreenSaverCheck() -> TimeInterval? {
        // Con la pantalla apagada o bloqueada no hay nada que vigilar: los avisos de
        // encendido y desbloqueo vuelven a programar el reloj.
        guard let delay = screenSaverTriggerDelay, !screenSaver.isScreenLocked, !screenSaver.areDisplaysAsleep
        else { return nil }
        // Respaldo por si se pierde el aviso de que el salvapantallas ha terminado.
        if screenSaver.isRunning { return 30 }
        // Ya lanzado y sin actividad del usuario: miramos de vez en cuando para rearmar.
        guard saverArmed else { return 10 }
        return max(1, TimeInterval(delay) - screenSaver.userIdleTime())
    }

    private func checkScreenSaverTrigger() {
        guard isActive, mode == .screenSaver else { return }
        if preferences.oledKeepDisplayOn, preferences.oledDelay == 0 {
            let delay = screenSaver.systemDelay()
            if delay != systemScreenSaverDelay { systemScreenSaverDelay = delay }
        }
        guard let delay = screenSaverTriggerDelay else { return }

        if screenSaver.isRunning {
            // Corrige el estado si nos perdimos el aviso de fin.
            screenSaver.sync()
            return
        }
        guard !screenSaver.isScreenLocked, !screenSaver.areDisplaysAsleep else { return }

        if screenSaver.userIdleTime() < TimeInterval(delay) - 0.5 {
            saverArmed = true
        } else if saverArmed {
            saverArmed = false
            screenSaver.sync()
            if !screenSaver.isRunning { screenSaver.start() }
        }
    }
}
