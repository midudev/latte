import AppKit
import Observation

/// Lo que `WakeController` necesita saber de la actividad de Claude (simulable en pruebas).
protocol ClaudeActivity: AnyObject {
    /// Qué Claude está trabajando ahora mismo (`nil` = ninguno).
    var working: ClaudeActivityMonitor.Source? { get }
    /// Sondear la actividad. Al desactivarlo, `working` pasa a `nil`.
    var isMonitoring: Bool { get set }
}

/// Detecta si Claude está **trabajando** (no solo abierto), sin permisos especiales.
///
/// **Claude Code** (terminal, IDE o la pestaña Code de la app) se reconoce por la ruta
/// de su ejecutable, se instale como se instale, y se considera ocupado con cualquiera
/// de estas señales:
/// - Tiene un `caffeinate` hijo: lo lanza mientras trabaja si su ajuste
///   `keepAwakeWhileWorking` está activado (lo está por defecto). Señal inmediata.
/// - Escribe en su transcript (`~/.claude/projects` o `CLAUDE_CONFIG_DIR`): cada mensaje,
///   respuesta y resultado de herramienta se guarda al momento. Cubre los modos sin
///   interfaz (IDE, SDK, app de escritorio).
/// - Gasta CPU: en el terminal anima el indicador mientras trabaja (~5 %); esperando
///   al usuario está a 0 %. Para empezar exige además actividad reciente en el transcript,
///   así escribir un mensaje largo no cuenta como trabajo.
/// - Ejecuta un comando: la herramienta Bash lanza cada comando en un shell hijo que carga
///   su instantánea del entorno (`…/shell-snapshots/snapshot-….sh`). Cubre las tareas en
///   segundo plano, durante las que Claude Code espera sin `caffeinate`, CPU ni transcript.
///   Un comando que no acaba (`npm run dev`, `tail -f`) sigue abierto aunque Claude termine:
///   como única señal cuenta solo hasta `CommandLimit.window` después de la última de otro tipo.
///
/// **App de Claude** (chat): mientras genera una respuesta sus procesos gastan CPU de
/// forma sostenida; abierta y en reposo, casi nada. Usarla (desplazarse, cambiar de chat)
/// gasta lo mismo que generar, así que solo empieza a contar sin actividad del usuario.
///
/// Para evitar falsos positivos hacen falta varias muestras seguidas para empezar y
/// para terminar. Solo sondea mientras `isMonitoring` está activado, y más despacio si no hay
/// ningún Claude abierto.
@Observable
final class ClaudeActivityMonitor: ClaudeActivity {
    nonisolated enum Source: Equatable, Sendable {
        case code
        case app

        var name: String {
            switch self {
            case .code: "Claude Code"
            case .app: "Claude"
            }
        }
    }

    /// Qué Claude está trabajando ahora mismo (`nil` = ninguno).
    private(set) var working: Source?

    var isMonitoring = false {
        didSet {
            guard isMonitoring != oldValue else { return }
            isMonitoring ? requestSample() : stop()
        }
    }

    nonisolated static let desktopBundleID = "com.anthropic.claudefordesktop"

    /// Segundos entre muestras con algún Claude abierto.
    nonisolated static let interval: TimeInterval = 5
    /// Y sin ninguno: solo hay que enterarse de que se abre.
    nonisolated static let idleInterval: TimeInterval = 15
    /// CPU de todos los procesos de la app de Claude a partir de la cual está generando.
    nonisolated static let appBusyCPU = 0.12
    /// Mirar la app (desplazarse, cambiar de chat) gasta tanta CPU como generar: para
    /// empezar a contar, el usuario debe llevar este tiempo sin tocar teclado ni ratón.
    /// Si lo está usando, el Mac no se dormirá de todos modos.
    nonisolated static let appUserIdle: TimeInterval = 15

    /// Las muestras recorren la tabla de procesos y las carpetas de transcripts: se toman
    /// en una cola propia para que un disco lento no bloquee el panel ni la barra de menús.
    @ObservationIgnored private let sampler: any ClaudeActivitySampling
    @ObservationIgnored private let queue = DispatchQueue(label: "app.latte.claude-activity", qos: .utility)
    /// La siguiente muestra. Se programa al terminar la anterior: nunca hay dos a la vez.
    @ObservationIgnored private var timer: Timer?
    /// Cambia al parar: descarta el resultado de una muestra que termine después.
    @ObservationIgnored private var generation = 0

    init(sampler: any ClaudeActivitySampling = ClaudeActivitySampler()) {
        self.sampler = sampler
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        generation += 1
        queue.async { [sampler] in sampler.reset() }
        if working != nil { working = nil }
    }

    private func requestSample() {
        let generation = generation
        // AppKit se consulta aquí, en el hilo principal; el resto, en la cola.
        let desktopApp = DesktopApp.running(bundleID: Self.desktopBundleID)
        queue.async { [sampler, weak self] in
            let sample = sampler.sample(desktopApp: desktopApp)
            Task { @MainActor [weak self] in
                guard let self, generation == self.generation else { return }
                if sample.working != working { working = sample.working }
                scheduleSample(in: sample.isOpen ? Self.interval : Self.idleInterval)
            }
        }
    }

    private func scheduleSample(in interval: TimeInterval) {
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.requestSample() }
        }
        timer.tolerance = interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

/// La app de Claude en marcha: su proceso principal y dónde está instalada.
nonisolated struct DesktopApp: Equatable, Sendable {
    var pid: pid_t
    /// Ruta del paquete, con `/` final.
    var path: String

    static func running(bundleID: String) -> DesktopApp? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
              let bundle = app.bundleURL
        else { return nil }
        return DesktopApp(pid: app.processIdentifier, path: bundle.path + "/")
    }
}
