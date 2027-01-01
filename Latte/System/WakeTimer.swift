import Foundation

/// El próximo despertar de Latte: como mucho hay uno. Mientras está pendiente, App Nap no
/// puede retrasarlo; sin ninguno, puede dormir a Latte.
final class WakeTimer {
    private let action: () -> Void
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    init(action: @escaping () -> Void) {
        self.action = action
    }

    /// Sustituye el despertar pendiente por otro dentro de `interval` segundos (`nil` = ninguno).
    func schedule(in interval: TimeInterval?) {
        timer?.invalidate()
        timer = nil

        guard let interval else {
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
            return
        }

        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep,
                reason: "Latte session in progress"
            )
        }
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.action() }
        }
        // Margen amplio para que macOS agrupe el despertar con otros cuando no corre prisa.
        timer.tolerance = interval >= 10 ? min(2, interval * 0.1) : 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
