import Foundation
import Observation
import Testing

/// Batería simulada: el test decide el nivel y si está conectado el cargador.
@Observable
final class FakeBattery: BatteryReading {
    var status: BatteryStatus?
    var isMonitoring = false
    func refresh() {}

    init(level: Int, onAC: Bool) {
        status = BatteryStatus(level: level, isOnAC: onAC, isCharging: onAC)
    }

    func plugIn() { status?.isOnAC = true }
}

/// Claude con batería baja: no se ofrece lo que no va a surtir efecto y, al recuperar
/// la alimentación, se reevalúa si Claude sigue trabajando.
@MainActor
struct WakeControllerBatteryTests {
    let preferences: Preferences
    let claude = FakeClaudeActivity()
    let battery = FakeBattery(level: 10, onAC: false)
    let clock = TestClock()
    let wake: WakeController

    init() {
        preferences = Preferences(defaults: .temporary())
        preferences.lowBatteryEnabled = true
        preferences.lowBatteryThreshold = 20
        preferences.claudeWatch = true
        wake = WakeController(
            preferences: preferences, claude: claude, battery: battery,
            clock: { [clock] in clock.now }
        )
    }

    private func settle() async {
        for _ in 0..<10 { await Task.yield() }
    }

    // MARK: Preguntar

    @Test func lowBatteryDoesNotOfferKeepingAwake() async {
        preferences.claudeAutoStart = false
        await settle()
        claude.working = .code
        await settle()
        #expect(wake.isBatteryLow)
        #expect(wake.claudeQuestion == nil)
    }

    @Test func pluggingInAsksIfClaudeIsStillWorking() async {
        preferences.claudeAutoStart = false
        await settle()
        claude.working = .code
        await settle()
        battery.plugIn()
        await settle()
        #expect(wake.claudeQuestion != nil)
    }

    @Test func pluggingInAfterClaudeFinishedDoesNotAsk() async {
        preferences.claudeAutoStart = false
        await settle()
        claude.working = .code
        await settle()
        claude.working = nil
        await settle()
        battery.plugIn()
        await settle()
        #expect(wake.claudeQuestion == nil)
    }

    // MARK: Automático

    /// Caso de la revisión: Claude empieza con batería baja y después se conecta el cargador.
    @Test func pluggingInStartsLatteInAutomaticMode() async {
        preferences.claudeAutoStart = true
        await settle()
        claude.working = .code
        await settle()
        #expect(!wake.isActive)

        battery.plugIn()
        await settle()
        #expect(wake.isClaudeHolding)
        #expect(wake.isActive)
    }

    @Test func turningOffTheLowBatteryPauseAlsoReevaluates() async {
        preferences.claudeAutoStart = true
        await settle()
        claude.working = .code
        await settle()
        preferences.lowBatteryEnabled = false
        await settle()
        #expect(wake.isClaudeHolding)
    }

    // MARK: Margen con batería baja

    /// Latte activo por Claude se pausa por batería baja y, ya en pausa, Claude termina.
    private func finishClaudeOnLowBattery() async {
        preferences.claudeAutoStart = true
        battery.status?.level = 50
        await settle()
        claude.working = .code
        await settle()
        #expect(wake.isActive)
        battery.status?.level = 10
        await settle()
        claude.working = nil
        await settle()
        #expect(!wake.isActive)
    }

    /// Al conectar el cargador horas después, Latte ni se reactiva ni avisa de que termina.
    @Test func graceExpiredOnLowBatteryIsForgottenWhenPluggingIn() async {
        var ended = 0
        wake.onSessionEnded = { if case .expired = $0 { ended += 1 } }
        await finishClaudeOnLowBattery()

        clock.advance(minutes: 180)
        battery.plugIn()
        await settle()
        #expect(!wake.isActive)
        wake.tick()
        #expect(ended == 0)
    }

    /// El Mac despierta con batería baja y el margen vencido: Latte ya estaba en pausa.
    @Test func wakingOnLowBatteryDoesNotAnnounceTheEnd() async {
        var ended = 0
        wake.onSessionEnded = { if case .expired = $0 { ended += 1 } }
        await finishClaudeOnLowBattery()

        clock.advance(minutes: 180)
        wake.tick()
        #expect(wake.claudeHold == nil)
        #expect(ended == 0)
    }

    @Test func graceStillRunningResumesWhenPluggingIn() async {
        await finishClaudeOnLowBattery()
        clock.advance(minutes: 5)
        battery.plugIn()
        await settle()
        #expect(wake.isClaudeHolding)
    }
}
