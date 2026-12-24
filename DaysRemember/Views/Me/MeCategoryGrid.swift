import SwiftUI

/// A compact two-column directory, with full-width names at accessibility sizes.
struct MeCategoryGrid: View {
    @Environment(DayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.editCategory) private var editCategory
    let byCategory: [String: [Day]]

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) { tiles }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 10) {
                tiles
            }
        }
    }

    @ViewBuilder private var tiles: some View {
        ForEach(store.categories) { category in
            let days = byCategory[category.id] ?? []
            CategoryTile(category: category, coverDay: days.first, count: days.count) {
                editCategory(category)
            }
        }
        Button { editCategory(nil) } label: {
            Label("新分类", systemImage: "plus")
                .font(Theme.sans(15, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: 58)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.hairlineStrong, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                }
                .contentShape(.rect)
        }
        .buttonStyle(PressableTileStyle())
        .accessibilityLabel("新建分类")
        .accessibilityIdentifier("addCategoryButton")
    }
}
