import Foundation
import Observation
import Testing

/// Energía simulada: recuerda qué se está reteniendo.
final class FakePower: PowerHolding {
    private(set) var system = false
    private(set) var display = false

    func hold(system: Bool, display: Bool) {
        self.system = system
        self.display = display
    }
}

/// Apps simuladas: el test abre y cierra las que quiera.
@Observable
final class FakeTriggers: AppTriggering {
    var running: [TriggerApp] = []
    var watched: [TriggerApp] = []
    func refresh() {}
}

/// Salvapantallas simulado, con el tiempo de inactividad que diga el test.
@Observable
final class FakeScreenSaver: ScreenSaving {
    var isRunning = false
    var isScreenLocked = false
    var areDisplaysAsleep = false
    @ObservationIgnored var idle: TimeInterval = 0
    @ObservationIgnored var delay: Int? = 600
    @ObservationIgnored private(set) var starts = 0

    func start() {
        starts += 1
        isRunning = true
    }

    func sync() {}
    func systemDelay() -> Int? { delay }
    func userIdleTime() -> TimeInterval { idle }
}

/// Qué retiene Latte en cada modo, cuándo lanza el salvapantallas y las apps disparadoras.
@MainActor
struct WakeControllerPowerTests {
    let preferences = Preferences(defaults: .temporary())
    let battery = FakeBattery(level: 80, onAC: false)
    let triggers = FakeTriggers()
    let screenSaver = FakeScreenSaver()
    let power = FakePower()
    let wake: WakeController

    private let keynote = TriggerApp(bundleID: "com.apple.iWork.Keynote", name: "Keynote", path: "/Applications/Keynote.app")

    init() {
        wake = WakeController(
            preferences: preferences, claude: FakeClaudeActivity(), battery: battery,
            triggers: triggers, screenSaver: screenSaver, power: power
        )
    }

    private func settle() async {
        for _ in 0..<10 { await Task.yield() }
    }

    // MARK: Aserciones

    @Test func displayModeHoldsSystemAndDisplay() {
        #expect(!power.system && !power.display)
        wake.start(minutes: 0)
        #expect(power.system && power.display)
        wake.deactivate()
        #expect(!power.system && !power.display)
    }

    @Test func oledModeLetsTheDisplaySleep() async {
        preferences.mode = .screenSaver
        wake.start(minutes: 0)
        #expect(power.system && !power.display)

        preferences.oledKeepDisplayOn = true
        await settle()
        #expect(power.display)
    }

    @Test func changingTheModeDuringASessionAppliesIt() async {
        wake.start(minutes: 0)
        preferences.mode = .screenSaver
        await settle()
        #expect(power.system && !power.display)
    }

    @Test func lowBatteryReleasesEverythingAndSaysSo() async {
        var level: Int?
        wake.onSessionEnded = { if case .lowBattery(let value) = $0 { level = value } }
        await settle()
        wake.start(minutes: 0)
        battery.status?.level = 20
        await settle()
        #expect(!power.system && !power.display)
        #expect(wake.pausedForBattery)
        #expect(level == 20)

        // Encenderlo a mano con batería baja se respeta.
        wake.start(minutes: 0)
        battery.status?.level = 19
        await settle()
        #expect(power.system)
    }

    // MARK: Salvapantallas

    /// Con un tiempo propio, Latte retiene la pantalla, lanza el salvapantallas al cumplirse
    /// y la suelta para que macOS pueda apagarla.
    @Test func startsTheScreenSaverAfterTheChosenDelay() async {
        preferences.mode = .screenSaver
        preferences.oledDelay = 60
        wake.start(minutes: 0)
        #expect(power.display)

        screenSaver.idle = 50
        wake.tick()
        #expect(screenSaver.starts == 0)

        screenSaver.idle = 60
        wake.tick()
        await settle()
        #expect(screenSaver.starts == 1)
        #expect(power.system && !power.display)
    }

    /// Si el salvapantallas se cierra sin que nadie toque el Mac, no se relanza en bucle.
    @Test func doesNotRestartTheScreenSaverUntilTheUserComesBack() async {
        preferences.mode = .screenSaver
        preferences.oledDelay = 60
        await settle()
        wake.start(minutes: 0)
        screenSaver.idle = 60
        wake.tick()
        screenSaver.isRunning = false
        await settle()
        screenSaver.idle = 90
        wake.tick()
        #expect(screenSaver.starts == 1)

        screenSaver.idle = 2
        wake.tick()
        screenSaver.idle = 60
        wake.tick()
        #expect(screenSaver.starts == 2)
    }

    @Test(arguments: [(locked: true, asleep: false), (locked: false, asleep: true)])
    func doesNotStartTheScreenSaverOnALockedOrDarkScreen(_ screen: (locked: Bool, asleep: Bool)) {
        preferences.mode = .screenSaver
        preferences.oledDelay = 60
        wake.start(minutes: 0)
        screenSaver.isScreenLocked = screen.locked
        screenSaver.areDisplaysAsleep = screen.asleep
        screenSaver.idle = 600
        wake.tick()
        #expect(screenSaver.starts == 0)
    }

    /// Bloquear el Mac sin salvapantallas a la vista: Latte no lo puede lanzar, así que suelta
    /// la pantalla para que macOS lo lance o la apague. Si no, el bloqueo se queda fijo en el OLED.
    @Test(arguments: [(delay: 60, keepDisplayOn: false), (delay: 0, keepDisplayOn: true)])
    func releasesALockedScreenWithoutScreenSaver(_ oled: (delay: Int, keepDisplayOn: Bool)) async {
        preferences.mode = .screenSaver
        preferences.oledDelay = oled.delay
        preferences.oledKeepDisplayOn = oled.keepDisplayOn
        await settle()
        wake.start(minutes: 0)
        #expect(power.display)
        screenSaver.isScreenLocked = true
        await settle()
        #expect(power.system && !power.display)

        // Con el salvapantallas ya en marcha, «mantener la pantalla encendida» vuelve a contar.
        screenSaver.isRunning = true
        await settle()
        #expect(power.display == oled.keepDisplayOn)

        screenSaver.isRunning = false
        screenSaver.isScreenLocked = false
        await settle()
        #expect(power.display)
    }

    @Test func doesNotStartTheScreenSaverWhenLatteIsOff() {
        preferences.mode = .screenSaver
        preferences.oledDelay = 60
        screenSaver.idle = 600
        wake.tick()
        #expect(screenSaver.starts == 0)
    }

    // MARK: Apps disparadoras

    /// También avisa si lo que mantenía despierto el Mac era una app, no una sesión manual.
    @Test func lowBatteryAlsoAnnouncesThePauseOfAnAutomaticSession() async {
        var levels: [Int] = []
        wake.onSessionEnded = { if case .lowBattery(let level) = $0 { levels.append(level) } }
        await settle()
        triggers.running = [keynote]
        await settle()
        battery.status?.level = 20
        await settle()
        battery.status?.level = 19
        await settle()
        #expect(!power.system && wake.pausedForBattery)
        #expect(levels == [20])

        battery.plugIn()
        await settle()
        #expect(wake.isAutomatic && power.system && !wake.pausedForBattery)
    }

    @Test func anOpenAppTurnsLatteOnUntilItQuits() async {
        await settle()
        triggers.running = [keynote]
        await settle()
        #expect(wake.isAutomatic && power.system)
        triggers.running = []
        await settle()
        #expect(!wake.isActive && !power.system)
    }

    @Test func turningLatteOffIsRespectedUntilTheAppQuits() async {
        await settle()
        triggers.running = [keynote]
        await settle()
        wake.toggle()
        await settle()
        #expect(!wake.isActive)

        triggers.running = []
        await settle()
        triggers.running = [keynote]
        await settle()
        #expect(wake.isAutomatic)
    }
}
