import SwiftUI

/// A category opens its days. The custom-category pencil is a separate tap target.
struct CategoryTile: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let category: CategoryDefinition
    let coverDay: Day?
    let count: Int
    var onEdit: () -> Void

    /// The first day's preset cover, or the category's default template.
    static func cover(categoryID: String, coverDay: Day?) -> PhotoStyle {
        if let coverDay, coverDay.photoData == nil { return coverDay.photo }
        return PhotoStyle.defaultCover(forCategoryID: categoryID) ?? coverDay?.photo ?? .systemDefault
    }

    var body: some View {
        HStack(spacing: 0) {
            NavigationLink(value: CategoryRoute.category(category.id)) {
                HStack(spacing: 8) {
                    if category.isSystem {
                        Circle().fill(category.tintInk).frame(width: 8, height: 8)
                    } else {
                        Image(systemName: category.symbolName)
                            .font(Theme.symbol(14, weight: .medium))
                            .foregroundStyle(category.tintInk)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            name
                            Spacer(minLength: 0)
                            countText
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            name
                            countText
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if category.isSystem {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, category.isSystem ? 12 : 0)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 58)
                .contentShape(.rect)
            }
            .buttonStyle(PressableTileStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(category.displayName)，\(count) 个日子")
            .accessibilityIdentifier("category-\(category.id)")
            .contextMenu {
                if !category.isSystem {
                    Button("编辑分类", systemImage: "pencil", action: onEdit)
                }
            } preview: {
                CategoryEditorPreview(name: category.displayName, icon: category.icon,
                                      colorToken: category.colorToken,
                                      cover: Self.cover(categoryID: category.id, coverDay: coverDay))
                    .frame(width: 260)
            }
            if !category.isSystem {
                Button(action: onEdit) {
                    Label("编辑分类", systemImage: "pencil")
                        .labelStyle(.iconOnly)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.ink2)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑\(category.displayName)")
                .accessibilityIdentifier("editCategory-\(category.id)")
                .help("编辑分类")
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var name: some View {
        Text(verbatim: category.displayName)
            .font(Theme.sans(15, weight: .medium))
            .foregroundStyle(Theme.ink)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
    }

    private var countText: some View {
        Text(count, format: .number)
            .font(Theme.sans(13))
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
    }
}
