import SwiftUI

// Same look as Jaude and Lucarne: content on a matte surface, Liquid Glass on controls only.
extension View {
    func panelSurface(radius: CGFloat = 12, highlighted: Bool = false) -> some View {
        background(.white.opacity(highlighted ? 0.12 : 0.06), in: .rect(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(.white.opacity(0.10), lineWidth: 1)
            )
    }

    @ViewBuilder
    func panelControl(tint: Color? = nil) -> some View {
        if #available(macOS 26, *) {
            glassEffect(
                .regular.tint(tint ?? .black.opacity(0.2)).interactive(),
                in: .rect(cornerRadius: 7, style: .continuous))
        } else {
            background(tint ?? .white.opacity(0.10), in: .rect(cornerRadius: 7, style: .continuous))
        }
    }
}

struct PanelIcon: View {
    let symbol: String
    var tint: Color?

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .frame(width: 18, height: 18)
            .padding(4)
            .panelControl(tint: tint)
    }
}

struct PanelButton: View {
    let symbol: String
    let help: LocalizedStringKey
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) { PanelIcon(symbol: symbol, tint: tint) }
            .buttonStyle(.plain)
            .help(help)
            .accessibilityLabel(help)
    }
}

struct TranscriptRow: View {
    let text: String
    let date: Date
    let copy: () -> Bool
    @State private var hovered = false
    @State private var copied = false

    var body: some View {
        Button {
            guard copy() else { return }
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(text.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 12))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Group {
                        if copied { Text("Copied") } else { Text(date, format: .relative(presentation: .named)) }
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(copied ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                }
                Spacer(minLength: 0)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(copied ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                    .opacity(hovered || copied ? 1 : 0.45)
                    .padding(.top, 1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(.rect)
            .panelSurface(radius: 10, highlighted: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(text)
        .accessibilityHint("Click to copy")
    }
}
