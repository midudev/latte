import AppKit
import Observation

/// Lo que `WakeController` necesita saber de las apps disparadoras (simulable en pruebas).
protocol AppTriggering: AnyObject {
    /// Apps vigiladas que están ahora mismo en ejecución.
    var running: [TriggerApp] { get }
    var watched: [TriggerApp] { get set }
    /// Relee las apps abiertas ahora.
    func refresh()
}

/// Vigila qué apps "disparadoras" están abiertas.
@Observable
final class AppTriggerMonitor: AppTriggering {
    private(set) var running: [TriggerApp] = []

    var watched: [TriggerApp] = [] {
        didSet {
            updateSubscription()
            refresh()
        }
    }

    @ObservationIgnored private var subscription: NSKeyValueObservation?

    /// Solo escucha si hay alguna app que vigilar. Se observa la lista de apps y no
    /// `didLaunchApplicationNotification`, que macOS no envía para las apps sin icono en el
    /// Dock (Docker, Ollama y otras de la barra de menús).
    private func updateSubscription() {
        if watched.isEmpty {
            subscription = nil
        } else if subscription == nil {
            subscription = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    func refresh() {
        guard !watched.isEmpty else {
            if !running.isEmpty { running = [] }
            return
        }
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let current = watched.filter { runningIDs.contains($0.bundleID) }
        if current != running { running = current }
    }

    /// Crea un `TriggerApp` a partir de la URL de un .app.
    static func app(at url: URL) -> TriggerApp? {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "")
        return TriggerApp(bundleID: id, name: name, path: url.path)
    }

    /// Apps habituales que suele interesar vigilar, si están instaladas.
    static func suggestions(excluding current: [TriggerApp]) -> [TriggerApp] {
        let ids = [
            "com.apple.iWork.Keynote", "us.zoom.xos", "com.microsoft.teams2", "com.apple.FinalCut",
            "com.obsproject.obs-studio", "com.apple.dt.Xcode", "com.apple.QuickTimePlayerX",
            "org.videolan.vlc", "com.apple.TV", "com.apple.Music", "com.hnc.Discord", "com.apple.FaceTime",
        ]
        let existing = Set(current.map(\.bundleID))
        return ids
            .filter { !existing.contains($0) }
            .compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            .compactMap(app(at:))
    }
}
