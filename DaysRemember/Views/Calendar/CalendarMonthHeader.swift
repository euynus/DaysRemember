import SwiftUI

/// Tap either the month title or 今天 to jump back to the current month.
struct CalendarMonthHeader: View {
    let monthDate: Date
    let isShowingCurrentMonth: Bool
    var onShowMonth: (_ offset: Int) -> Void = { _ in }
    var onShowCurrentMonth: () -> Void = {}

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onShowCurrentMonth) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: AppLocalization.isEnglish ? 7 : 0) {
                        if AppLocalization.isEnglish { month }
                        year
                        if !AppLocalization.isEnglish { month }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        year.font(Theme.sans(13, weight: .medium)).foregroundStyle(Theme.muted)
                        month.lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .font(Theme.sans(26, weight: .bold, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "\(CNDate.year(monthDate)) \(CNDate.month(monthDate))，回到本月", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
            arrow("chevron.left", label: "上个月", offset: -1)
            if !isShowingCurrentMonth {
                Button(action: onShowCurrentMonth) {
                    Text("今天")
                        .font(Theme.sans(14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("calendar.today")
            }
            arrow("chevron.right", label: "下个月", offset: 1)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.bottom, 10)
    }

    private var year: Text { Text(CNDate.year(monthDate)) }
    private var month: Text { Text(CNDate.month(monthDate)) }

    private func arrow(_ symbol: String, label: LocalizedStringKey, offset: Int) -> some View {
        Button { onShowMonth(offset) } label: {
            Image(systemName: symbol)
                .font(Theme.symbol(16, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(Text(label))
    }
}
