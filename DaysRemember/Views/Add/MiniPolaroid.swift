import SwiftUI

/// Compact cover swatch with an explicit selection outline.
struct MiniPolaroid<Content: View>: View {
    let selected: Bool
    let tint: Color
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(5)
            .background(tint, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Theme.accent : .clear, lineWidth: 2)
            }
            .overlay(alignment: .bottomTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Theme.accent)
                        .padding(3)
                        .accessibilityHidden(true)
                }
            }
    }
}
