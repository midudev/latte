import Foundation

/// Qué hace Latte con Claude: mantenerse activo mientras trabaja, el margen que sigue y los
/// «no» del usuario. Solo estado y transiciones; la hora y la energía son de `WakeController`.
nonisolated struct ClaudePolicy: Equatable {
    typealias Source = ClaudeActivityMonitor.Source

    /// Margen tras terminar Claude antes de dejar dormir al Mac.
    static let graceMinutes = 15
    static let grace = TimeInterval(graceMinutes * 60)

    /// Latte se mantiene activo por Claude: mientras trabaja y un margen después.
    struct Hold: Equatable {
        /// Qué Claude trabajaba por última vez (para el nombre en la barra de menús).
        var source: Source
        /// El margen; `nil` mientras Claude sigue trabajando.
        var grace: DateInterval?

        var graceEnd: Date? { grace?.end }
    }

    /// «No» a un Claude concreto (apagar Latte o «Ahora no» mientras trabaja).
    struct Decline: Equatable {
        var source: Source
        /// Cuándo volver a preguntar, para que varias sesiones encadenadas no dejen el «no» en
        /// pie para siempre. En automático es `nil` (hasta que termine): no se pregunta, así
        /// que al caducar Latte se encendería solo después de apagarlo a mano.
        var until: Date?
    }

    private(set) var hold: Hold?
    private(set) var decline: Decline?

    // MARK: - Decisiones del usuario

    /// Mantener despierto el Mac hasta que `source` termine, más el margen.
    mutating func keepAwake(for source: Source) {
        hold = Hold(source: source)
    }

    /// Latte deja de estar activo por Claude (lo sustituye una sesión manual o se apaga).
    mutating func release() {
        hold = nil
    }

    /// No volver a preguntar por el Claude que trabaja ahora (`nil` = ninguno, nada que recordar).
    mutating func decline(_ working: Source?, until: Date?) {
        decline = working.map { Decline(source: $0, until: until) }
    }

    mutating func forgetDecline() {
        decline = nil
    }

    mutating func extendGrace(by interval: TimeInterval, at now: Date) {
        guard let grace = hold?.grace else { return }
        hold?.grace = DateInterval(start: grace.start, end: max(grace.end, now).addingTimeInterval(interval))
    }

    // MARK: - Lo que hace Claude

    /// Claude ha empezado, terminado o cambiado. Con la detección apagada (`isWatching`),
    /// un aviso tardío del monitor no renueva el margen.
    mutating func workingChanged(to source: Source?, isWatching: Bool, at now: Date) {
        guard let source else {
            startGrace(at: now)
            decline = nil
            return
        }
        // Claude Code va por delante de la app: si solo queda la app, ha terminado.
        if source == .app, decline?.source == .code { decline = nil }
        if isWatching, hold != nil { hold = Hold(source: source) }
    }

    /// Detección desactivada: si Latte seguía activo por Claude, solo queda el margen con un
    /// fin fijo, que ningún trabajo posterior renueva.
    mutating func stopWatching(at now: Date) {
        startGrace(at: now)
        decline = nil
    }

    private mutating func startGrace(at now: Date) {
        guard hold != nil, hold?.grace == nil else { return }
        hold?.grace = DateInterval(start: now, duration: Self.grace)
    }

    // MARK: - Paso del tiempo

    /// El «no» sigue en pie: es para el Claude que trabaja ahora y no ha caducado.
    func isDeclined(_ working: Source?, at now: Date) -> Bool {
        guard let decline, decline.source == working else { return false }
        return decline.until.map { now < $0 } ?? true
    }

    mutating func expireDecline(at now: Date) {
        if let until = decline?.until, now >= until { decline = nil }
    }

    /// Termina el margen si ya ha vencido. Devuelve si lo ha hecho.
    mutating func expireGrace(at now: Date) -> Bool {
        guard let end = hold?.graceEnd, now >= end else { return false }
        hold = nil
        return true
    }
}
