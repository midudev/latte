import AppKit
import Observation
import OSLog

/// Lo que `WakeController` necesita del salvapantallas y las pantallas (simulable en pruebas).
protocol ScreenSaving: AnyObject {
    var isRunning: Bool { get }
    var isScreenLocked: Bool { get }
    var areDisplaysAsleep: Bool { get }
    /// Inicia el salvapantallas ahora mismo.
    func start()
    /// Comprueba si el salvapantallas está realmente en pantalla.
    func sync()
    /// Segundos de inactividad tras los que macOS inicia el salvapantallas (0 = nunca).
    func systemDelay() -> Int?
    /// Segundos que lleva el usuario sin tocar teclado ni ratón.
    func userIdleTime() -> TimeInterval
}

/// Arranca el salvapantallas de macOS y sigue su estado, el de las pantallas y el bloqueo.
@Observable
final class ScreenSaverController: ScreenSaving {
    private(set) var isRunning = false
    private(set) var isScreenLocked = false
    private(set) var areDisplaysAsleep = false

    @ObservationIgnored private var tokens: [NSObjectProtocol] = []
    /// Última señal de arranque: durante unos segundos no la contradecimos
    /// (las ventanas del salvapantallas tardan un poco en aparecer).
    @ObservationIgnored private var lastStartSignal = Date.distantPast

    private static let engineBundleID = "com.apple.ScreenSaver.Engine"
    private static let engineURL = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")

    init() {
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, "com.apple.screensaver.didstart") { $0.markStarted() }
        observe(distributed, "com.apple.screensaver.didstop") { $0.isRunning = false }
        observe(distributed, "com.apple.screenIsLocked") { $0.isScreenLocked = true }
        observe(distributed, "com.apple.screenIsUnlocked") { $0.isScreenLocked = false }

        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.areDisplaysAsleep = true }
        observe(workspace, NSWorkspace.screensDidWakeNotification.rawValue) { $0.areDisplaysAsleep = false }

        sync()
    }

    func start() {
        markStarted()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: Self.engineURL, configuration: configuration) { _, error in
            if let error { Logger(category: "screensaver").error("Couldn't start the screen saver: \(error)") }
        }
    }

    /// El proceso `ScreenSaverEngine` puede seguir vivo después de cerrarse, así que miramos
    /// sus ventanas.
    func sync() {
        guard Date().timeIntervalSince(lastStartSignal) > 4 else { return }
        let visible = Self.engineHasVisibleWindows()
        if visible != isRunning { isRunning = visible }
    }

    func systemDelay() -> Int? {
        let domain = "com.apple.screensaver" as CFString
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        let value = CFPreferencesCopyValue("idleTime" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        return (value as? NSNumber)?.intValue
    }

    func userIdleTime() -> TimeInterval { UserActivity.idleTime() }

    // MARK: - Privado

    private func markStarted() {
        lastStartSignal = Date()
        isRunning = true
    }

    private static func engineHasVisibleWindows() -> Bool {
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: engineBundleID).map(\.processIdentifier))
        guard !pids.isEmpty,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return false }
        return windows.contains { window in
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t else { return false }
            return pids.contains(pid)
        }
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ apply: @escaping @MainActor (ScreenSaverController) -> Void) {
        let token = center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                apply(self)
            }
        }
        tokens.append(token)
    }
}
