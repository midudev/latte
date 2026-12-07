import Foundation
import IOKit.pwr_mgt

/// Envoltorio de una aserción de IOKit (lo mismo que usa `caffeinate`).
/// Se libera explícitamente con `release()` o al destruirse.
final class PowerAssertion {
    enum Kind: String {
        /// Impide que la pantalla se apague por inactividad (y con ello el salvapantallas).
        case preventDisplaySleep = "PreventUserIdleDisplaySleep"
        /// Impide que el sistema entre en reposo por inactividad. La pantalla puede apagarse.
        case preventSystemSleep = "PreventUserIdleSystemSleep"
    }

    let kind: Kind
    private var id = IOPMAssertionID(0)

    init?(_ kind: Kind, reason: String) {
        self.kind = kind
        var newID = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
            kind.rawValue as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &newID
        )
        guard result == kIOReturnSuccess else { return nil }
        id = newID
    }

    func release() {
        guard id != 0 else { return }
        IOPMAssertionRelease(id)
        id = 0
    }

    isolated deinit {
        release()
    }
}
