import AppKit
import SwiftUI

/// Campo para grabar un atajo de teclado global.
struct ShortcutRecorder: View {
    @Binding var combo: HotKeyCombo?

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                isRecording ? stopRecording() : startRecording()
            } label: {
                title
                    .font(.system(.body, design: .rounded).weight(.medium))
                    .frame(minWidth: 110)
            }
            .buttonStyle(.glass)
            .tint(isRecording ? .accentColor : nil)

            if combo != nil, !isRecording {
                Button {
                    combo = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Remove shortcut")
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private var title: Text {
        if isRecording { return Text("Press shortcut…") }
        if let display = combo?.display { return Text(verbatim: display) }
        return Text("Record shortcut")
    }

    private func startRecording() {
        isRecording = true
        HotKeyCenter.shared.suspend(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc
                stopRecording()
            } else if let newCombo = HotKeyCombo.from(event: event) {
                combo = newCombo
                stopRecording()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        HotKeyCenter.shared.suspend(false)
    }
}
