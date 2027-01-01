import Foundation
import IOKit.pwr_mgt
import OSLog

/// Lo que `WakeController` retiene para que el Mac no duerma (simulable en pruebas).
protocol PowerHolding: AnyObject {
    /// Impedir el reposo del sistema y el apagado de la pantalla, o soltarlos.
    func hold(system: Bool, display: Bool)
}

/// Las dos aserciones de Latte. Solo crea o suelta la que cambia.
final class PowerAssertions: PowerHolding {
    private var system: PowerAssertion?
    private var display: PowerAssertion?

    func hold(system wantsSystem: Bool, display wantsDisplay: Bool) {
        if !wantsSystem {
            system = nil
        } else if system == nil {
            system = PowerAssertion(.preventSystemSleep, reason: "Latte is keeping the Mac awake")
        }
        if !wantsDisplay {
            display = nil
        } else if display == nil {
            display = PowerAssertion(.preventDisplaySleep, reason: "Latte is keeping the display on")
        }
    }
}

/// Envoltorio de una aserción de IOKit (lo mismo que usa `caffeinate`). Se libera al destruirse.
private final class PowerAssertion {
    enum Kind: String {
        /// Impide que la pantalla se apague por inactividad (y con ello el salvapantallas).
        case preventDisplaySleep = "PreventUserIdleDisplaySleep"
        /// Impide que el sistema entre en reposo por inactividad. La pantalla puede apagarse.
        case preventSystemSleep = "PreventUserIdleSystemSleep"
    }

    private let id: IOPMAssertionID

    init?(_ kind: Kind, reason: String) {
        var id = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
            kind.rawValue as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &id
        )
        guard result == kIOReturnSuccess else {
            Logger(category: "power").error("Couldn't create \(kind.rawValue, privacy: .public): \(result)")
            return nil
        }
        self.id = id
    }

    isolated deinit {
        IOPMAssertionRelease(id)
    }
}
