import SwiftUI

/// Title, optional value and a chevron. Long status messages wrap below the title.
struct MeRowLabel: View {
    let title: String
    var value: String? = nil
    var valueColor = Theme.muted
    var showsChevron = true
    var trailingSymbol = "chevron.right"

    var body: some View {
        HStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    rowTitle
                    Spacer(minLength: 0)
                    rowValue
                }
                VStack(alignment: .leading, spacing: 4) {
                    rowTitle
                    rowValue
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: trailingSymbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }

    private var rowTitle: some View {
        Text(title)
            .font(Theme.sans(16, weight: .medium))
            .foregroundStyle(Theme.ink)
    }

    @ViewBuilder private var rowValue: some View {
        if let value {
            Text(verbatim: value)
                .font(Theme.sans(13))
                .foregroundStyle(valueColor)
        }
    }
}
