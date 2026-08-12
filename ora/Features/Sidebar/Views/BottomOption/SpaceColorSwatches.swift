import SwiftUI

/// Preset accent swatches for a space, Arc-style. The first entry is "no color".
struct SpaceColorSwatches: View {
    @Binding var selectedHex: String?

    @Environment(\.theme) private var theme

    static let presets: [String] = [
        "#5E8DF7", // blue
        "#7A6BF2", // violet
        "#B55AE0", // purple
        "#E05A8B", // pink
        "#E0645A", // red
        "#E8964C", // orange
        "#D9B13F", // yellow
        "#53B476", // green
        "#4CA9A2" // teal
    ]

    var body: some View {
        HStack(spacing: 6) {
            swatch(hex: nil)
            ForEach(Self.presets, id: \.self) { hex in
                swatch(hex: hex)
            }
        }
    }

    @ViewBuilder
    private func swatch(hex: String?) -> some View {
        let isSelected = selectedHex == hex
        Button {
            selectedHex = hex
        } label: {
            ZStack {
                if let hex {
                    Circle().fill(Color(hex: hex))
                } else {
                    Circle()
                        .strokeBorder(theme.mutedForeground.opacity(0.5), lineWidth: 1)
                    Image(systemName: "slash.circle")
                        .font(.system(size: 10))
                        .foregroundColor(theme.mutedForeground.opacity(0.6))
                }
            }
            .frame(width: 18, height: 18)
            .overlay(
                Circle()
                    .strokeBorder(
                        isSelected ? theme.foreground.opacity(0.9) : .clear,
                        lineWidth: 2
                    )
                    .padding(-3)
            )
        }
        .buttonStyle(.plain)
        .help(hex == nil ? "No Color" : "")
    }
}
