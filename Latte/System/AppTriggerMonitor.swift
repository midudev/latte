import AppKit
import Observation

/// Vigila qué apps "disparadoras" están abiertas.
@Observable
final class AppTriggerMonitor {
    /// Apps vigiladas que están ahora mismo en ejecución.
    private(set) var running: [TriggerApp] = []

    var watched: [TriggerApp] = [] {
        didSet {
            updateSubscription()
            refresh()
        }
    }

    @ObservationIgnored private var tokens: [NSObjectProtocol] = []

    /// Solo escucha los lanzamientos de apps si hay alguna que vigilar.
    private func updateSubscription() {
        let center = NSWorkspace.shared.notificationCenter
        if watched.isEmpty {
            tokens.forEach(center.removeObserver)
            tokens = []
        } else if tokens.isEmpty {
            tokens = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification].map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh() }
                }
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
