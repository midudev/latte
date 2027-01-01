import Foundation
import Testing

/// Muestreo lento simulado (un disco lento o muchas carpetas): no termina hasta que el test
/// llama a `finish()`. Anota en qué hilo se ejecutó.
final class SlowSampler: ClaudeActivitySampling, @unchecked Sendable {
    private let lock = NSLock()
    private let finished = DispatchSemaphore(value: 0)
    private let result: ClaudeActivityMonitor.Source?
    private var _ranOnMain = false
    private var _samples = 0
    private var _resets = 0

    init(result: ClaudeActivityMonitor.Source?) {
        self.result = result
    }

    var ranOnMain: Bool { lock.withLock { _ranOnMain } }
    var samples: Int { lock.withLock { _samples } }
    var resets: Int { lock.withLock { _resets } }

    func finish() { finished.signal() }

    func sample(desktopApp: DesktopApp?) -> ClaudeSample {
        lock.withLock {
            _samples += 1
            if Thread.isMainThread { _ranOnMain = true }
        }
        // Con límite: si el muestreo volviera al hilo principal, el test falla en vez de colgarse.
        _ = finished.wait(timeout: .now() + 5)
        return ClaudeSample(working: result, isOpen: true)
    }

    func reset() { lock.withLock { _resets += 1 } }
}

@MainActor
struct ClaudeActivityMonitorTests {
    /// Espera (sin bloquear) a que se cumpla la condición, como mucho 5 segundos.
    private func wait(until condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    @Test func slowSamplingDoesNotBlockTheMainThread() async throws {
        let sampler = SlowSampler(result: .code)
        let monitor = ClaudeActivityMonitor(sampler: sampler)

        // Activar la vigilancia vuelve enseguida aunque la muestra siga en curso.
        monitor.isMonitoring = true
        try await wait { sampler.samples == 1 }
        #expect(!sampler.ranOnMain)
        #expect(monitor.working == nil)

        sampler.finish()
        try await wait { monitor.working == .code }
        #expect(monitor.working == .code)
        monitor.isMonitoring = false
    }

    @Test func stoppingDiscardsASampleStillInProgress() async throws {
        let sampler = SlowSampler(result: .code)
        let monitor = ClaudeActivityMonitor(sampler: sampler)

        monitor.isMonitoring = true
        monitor.isMonitoring = false
        sampler.finish()
        // `reset()` va en la misma cola, después de la muestra: su resultado ya se ha enviado.
        try await wait { sampler.resets == 1 }
        for _ in 0..<10 { await Task.yield() }
        #expect(sampler.samples == 1)
        #expect(monitor.working == nil)
    }
}
