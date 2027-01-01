import Darwin
import Foundation
import OSLog

/// Toma una muestra de la actividad de Claude. Se llama siempre desde la misma cola,
/// nunca desde el hilo principal (simulable en pruebas).
nonisolated protocol ClaudeActivitySampling: Sendable {
    /// `desktopApp`: la app de Claude si está abierta.
    func sample(desktopApp: DesktopApp?) -> ClaudeSample
    func reset()
}

nonisolated struct ClaudeSample: Equatable, Sendable {
    /// Qué Claude está trabajando (`nil` = ninguno).
    var working: ClaudeActivityMonitor.Source?
    /// Hay algún Claude abierto, aunque no trabaje.
    var isOpen: Bool
}

/// Muestreo real: procesos, CPU, `caffeinate` y transcripts. Guarda estado entre muestras
/// (tiempos de CPU, histéresis), así que solo debe usarse desde una única cola.
nonisolated final class ClaudeActivitySampler: ClaudeActivitySampling, @unchecked Sendable {
    private static let log = Logger(category: "claude")

    /// Muestras ocupadas seguidas para darlo por trabajando (≈10 s).
    private static let startSamples = 2
    /// Muestras en reposo seguidas para darlo por terminado (≈20 s): pausas entre pasos.
    private static let stopSamples = 4
    /// CPU (1 = un núcleo) de **una** sesión de Claude Code a partir de la cual está ocupada.
    /// Medido: trabajando ~5 %; esperando al usuario 0–1,1 %. Se mira cada sesión por
    /// separado: sumarlas haría que varias sesiones en reposo pareciesen una trabajando.
    private static let codeBusyCPU = 0.03
    /// Una escritura en el transcript más reciente que esto es trabajo en curso.
    private static let transcriptFresh: TimeInterval = ClaudeActivityMonitor.interval + 1
    /// Actividad reciente que valida la CPU al empezar (el usuario envió algo).
    private static let transcriptRecent: TimeInterval = 120

    private var cpuTimes: [pid_t: UInt64] = [:]
    private var lastSampleAt: UInt64 = 0
    private var code = Hysteresis()
    private var commandLimit = CommandLimit()
    private var app = Hysteresis()
    private let transcripts = TranscriptWatcher()

    init() {}

    func reset() {
        cpuTimes = [:]
        lastSampleAt = 0
        code = Hysteresis()
        commandLimit = CommandLimit()
        app = Hysteresis()
        transcripts.reset()
    }

    func sample(desktopApp: DesktopApp?) -> ClaudeSample {
        let table = ProcessTable.snapshot()
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let elapsed = lastSampleAt == 0 ? 0 : now - lastSampleAt
        lastSampleAt = now

        var newTimes: [pid_t: UInt64] = [:]
        /// Uso de CPU de cada proceso desde la muestra anterior (sin referencia previa, no aparece).
        func usages(_ pids: [pid_t]) -> [Double] {
            pids.compactMap { pid in
                let time = ProcessTable.cpuTime(of: pid)
                newTimes[pid] = time
                guard let old = cpuTimes[pid], time >= old, elapsed > 0 else { return nil }
                return Double(time - old) / Double(elapsed)
            }
        }

        // Claude Code
        let codePIDs = table.claudeCodePIDs()
        let codeOwners = Set(codePIDs)
        let codeOn: Bool
        if codePIDs.isEmpty {
            code = Hysteresis()
            codeOn = false
        } else {
            let caffeinated = table.hasCaffeinate(under: codeOwners)
            let toolShell = !caffeinated && table.hasToolShell(under: codeOwners)
            let busyCPU = usages(codePIDs).contains { $0 >= Self.codeBusyCPU }
            let sinceWrite = caffeinated ? nil : transcripts.secondsSinceLastWrite(in: table.configDirectories(of: codePIDs))
            let fresh = sinceWrite.map { $0 <= Self.transcriptFresh } ?? false
            // Sin transcripts que mirar (ruta desconocida), la CPU basta.
            let cpuCounts = code.isOn || sinceWrite.map { $0 <= Self.transcriptRecent } ?? true
            let otherSignal = caffeinated || fresh || (busyCPU && cpuCounts)
            let runningCommand = commandLimit.counts(
                command: toolShell, otherSignal: otherSignal, at: TimeInterval(now) / 1e9)
            let busy = otherSignal || runningCommand
            Self.log.debug("code pids=\(codePIDs.count) caffeinate=\(caffeinated) command=\(runningCommand) cpu=\(busyCPU) sinceWrite=\(sinceWrite ?? -1, format: .fixed(precision: 0)) busy=\(busy)")
            codeOn = code.feed(busy, immediately: caffeinated, start: Self.startSamples, stop: Self.stopSamples)
        }

        // App de Claude (sus procesos, sin contar el Claude Code que lleve dentro)
        let appPIDs = desktopApp.map { table.pids(of: $0, excluding: codeOwners) } ?? []
        let appOn: Bool
        if appPIDs.isEmpty {
            app = Hysteresis()
            appOn = false
        } else {
            // La app es un único programa repartido en varios procesos: aquí sí se suman.
            let appUsage = usages(appPIDs).reduce(0, +)
            let userIdle = UserActivity.idleTime()
            let busy = ClaudeActivityMonitor.appIsBusy(cpu: appUsage, userIdle: userIdle, alreadyOn: app.isOn)
            Self.log.debug("app pids=\(appPIDs.count) cpu=\(appUsage * 100, format: .fixed(precision: 1))% idle=\(userIdle, format: .fixed(precision: 0))s busy=\(busy)")
            appOn = app.feed(busy, start: Self.startSamples, stop: Self.stopSamples)
        }

        cpuTimes = newTimes
        return ClaudeSample(
            working: codeOn ? .code : (appOn ? .app : nil),
            isOpen: !codePIDs.isEmpty || desktopApp != nil
        )
    }
}

extension ClaudeActivityMonitor {
    /// Una muestra de la app de Claude cuenta como trabajo si gasta CPU y el usuario no la
    /// está usando. Ya en marcha, basta la CPU: tocar el ratón no corta una respuesta.
    nonisolated static func appIsBusy(cpu: Double, userIdle: TimeInterval, alreadyOn: Bool) -> Bool {
        cpu >= appBusyCPU && (alreadyOn || userIdle >= appUserIdle)
    }
}

/// Un comando en marcha (shell de la herramienta Bash) como única señal de trabajo cuenta
/// como mucho `window` segundos desde la última señal de otro tipo (`caffeinate`, transcript
/// o CPU). Cubre una descarga larga sin que un servidor olvidado retenga el Mac para siempre.
nonisolated struct CommandLimit {
    static let window: TimeInterval = 60 * 60

    /// Última señal de otro tipo; `nil` hasta la primera muestra.
    private var lastOtherSignal: TimeInterval?

    /// `now`: segundos de un reloj monótono.
    mutating func counts(command: Bool, otherSignal: Bool, at now: TimeInterval) -> Bool {
        // Sin referencia (Latte arranca con el comando ya en marcha), se empieza a contar ahora.
        if otherSignal || lastOtherSignal == nil { lastOtherSignal = now }
        guard command, let last = lastOtherSignal else { return false }
        return now - last <= Self.window
    }
}

/// Encendido tras `start` muestras ocupadas seguidas; apagado tras `stop` en reposo.
nonisolated private struct Hysteresis {
    private(set) var isOn = false
    private var busy = 0
    private var idle = 0

    mutating func feed(_ sample: Bool, immediately: Bool = false, start: Int, stop: Int) -> Bool {
        if sample {
            busy += 1
            idle = 0
            if immediately || busy >= start { isOn = true }
        } else {
            idle += 1
            busy = 0
            if idle >= stop { isOn = false }
        }
        return isOn
    }
}
