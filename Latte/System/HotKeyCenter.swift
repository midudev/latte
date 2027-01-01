import AppKit
import Carbon.HIToolbox
import OSLog

/// Atajo de teclado global mediante Carbon (no necesita permisos de accesibilidad).
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    var onPress: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var current: HotKeyCombo?
    private var isSuspended = false

    func register(_ combo: HotKeyCombo?) {
        current = combo
        apply()
    }

    /// Desactiva el atajo temporalmente (por ejemplo, mientras se graba uno nuevo).
    func suspend(_ suspended: Bool) {
        isSuspended = suspended
        apply()
    }

    private func apply() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        guard let combo = current, !isSuspended else { return }
        installHandlerIfNeeded()
        let id = EventHotKeyID(signature: OSType(0x4C41_5454), id: 1) // 'LATT'
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr { Logger(category: "hotkey").error("Couldn't register the shortcut: \(status)") }
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { HotKeyCenter.shared.onPress?() }
            return noErr
        }, 1, &spec, nil, &handlerRef)
    }
}

extension HotKeyCombo {
    /// Crea un atajo a partir de una pulsación. Exige ⌘, ⌃ u ⌥ salvo en teclas de función.
    static func from(event: NSEvent) -> HotKeyCombo? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let keyCode = UInt32(event.keyCode)
        let isFunctionKey = functionKeys[keyCode] != nil
        guard isFunctionKey || !flags.intersection([.command, .control, .option]).isEmpty else { return nil }

        var carbon: UInt32 = 0
        var symbols = ""
        if flags.contains(.control) { carbon |= UInt32(controlKey); symbols += "⌃" }
        if flags.contains(.option) { carbon |= UInt32(optionKey); symbols += "⌥" }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey); symbols += "⇧" }
        if flags.contains(.command) { carbon |= UInt32(cmdKey); symbols += "⌘" }

        let key = functionKeys[keyCode] ?? specialKeys[keyCode]
            // Sin ⇧ tampoco: ⇧⌘1 es «⇧⌘1», no «⇧⌘!».
            ?? (event.characters(byApplyingModifiers: []) ?? "").uppercased()
        guard !key.isEmpty else { return nil }
        return HotKeyCombo(keyCode: keyCode, modifiers: carbon, display: symbols + key)
    }

    private static let functionKeys: [UInt32: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    private static let specialKeys: [UInt32: String] = [
        49: String(localized: "Space"), 36: "↩", 48: "⇥", 51: "⌫", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
    ]
}
