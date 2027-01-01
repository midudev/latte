import CoreGraphics
import Foundation
import IOKit

nonisolated enum UserActivity {
    /// Segundos de inactividad del usuario, con el mismo contador que usa macOS para
    /// el salvapantallas y el apagado de pantalla (`HIDIdleTime`, que también respeta
    /// la actividad declarada por otras apps, como las de vídeo).
    static func idleTime() -> TimeInterval {
        if let nanoseconds = hidIdleTime() { return TimeInterval(nanoseconds) / 1_000_000_000 }
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 } // kCGAnyInputEventType
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    private static func hidIdleTime() -> UInt64? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue()
        return (value as? NSNumber)?.uint64Value
    }
}
