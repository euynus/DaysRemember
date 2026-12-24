import SwiftUI

/// The selected icon and colour, paired with the category's usual cover.
struct CategoryEditorPreview: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let name: String
    let icon: String
    let colorToken: CategoryColorToken
    let cover: PhotoStyle

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Label(colorToken.label, systemImage: CategoryDefinition.symbolName(for: icon))
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(colorToken.color)
                Text(trimmed.isEmpty ? String(localized: "分类名称", bundle: AppLocalization.bundle, locale: AppLocalization.locale) : trimmed)
                    .font(Theme.serif(21))
                    .foregroundStyle(trimmed.isEmpty ? Theme.onPastel : Theme.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                FlatCover(style: cover).frame(width: 72, height: 72)
            }
        }
        .padding(18)
        .background(colorToken.soft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
