import SwiftUI

/// Duraciones rápidas: un clic activa (o reinicia) la sesión con ese tiempo.
struct DurationGrid: View {
    @Environment(WakeController.self) private var wake

    @State private var showsUntil = false
    @State private var untilDate = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now

    private static let presets = [0, 15, 30, 60, 120, 240, 480]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Duración")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Self.presets, id: \.self) { minutes in
                    chip(isSelected: wake.session?.preset == minutes) {
                        wake.start(minutes: minutes)
                        showsUntil = false
                    } label: {
                        if minutes == 0 {
                            Image(systemName: "infinity").fontWeight(.semibold)
                        } else {
                            Text(label(minutes))
                        }
                    }
                    .help(minutes == 0 ? "Sin límite de tiempo" : "Durante \(Format.duration(minutes: minutes))")
                }

                chip(isSelected: showsUntil || (wake.session != nil && wake.session?.preset == nil)) {
                    withAnimation(.spring(duration: 0.3)) { showsUntil.toggle() }
                } label: {
                    Text("Hasta…")
                }
                .help("Hasta una hora concreta")
            }

            if showsUntil {
                HStack {
                    Label("Hasta las", systemImage: "clock")
                        .foregroundStyle(.secondary)
                    DatePicker("Hora", selection: $untilDate, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                    Spacer()
                    Button("Activar") {
                        wake.start(until: untilDate)
                        withAnimation(.spring(duration: 0.3)) { showsUntil = false }
                    }
                    .buttonStyle(.glassProminent)
                    .tint(wake.mode.tint)
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .card(cornerRadius: 14)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func label(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h"
    }

    @ViewBuilder
    private func chip(isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        let content = label()
            .font(.callout.weight(.medium))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)

        if isSelected {
            Button(action: action) { content }
                .buttonStyle(.glassProminent)
                .tint(wake.mode.tint)
        } else {
            Button(action: action) { content }
                .buttonStyle(.glass)
        }
    }
}
