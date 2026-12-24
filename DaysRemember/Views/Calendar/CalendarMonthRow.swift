import SwiftUI

/// A dated occurrence in the agenda, which can differ from the next one on Home.
struct CalendarMonthRow: View {
    @Environment(\.currentDay) private var today
    @Environment(DayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let day: Day
    let date: Date
    var onOpen: (Day) -> Void = { _ in }

    var body: some View {
        let category = store.category(for: day)
        let metadata = subtitle(for: day, label: category.displayName)
        let cal = CNDate.calendar
        let dateText = cal.isDate(date, equalTo: today, toGranularity: .year) ? CNDate.short(date) : CNDate.full(date)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return Button { onOpen(day) } label: {
            layout {
                if !dynamicTypeSize.isAccessibilitySize {
                    CoverArt(day: day, photoCornerRadius: 12, maximumPixelSize: 192, decodesAsynchronously: true)
                        .frame(width: 44, height: 44)
                        .background(category.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: day.title)
                        .font(Theme.sans(16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: metadata)
                        .font(Theme.sans(12))
                        .foregroundStyle(Theme.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(dateText)
                    .font(Theme.sans(14, weight: .medium))
                    .foregroundStyle(cal.isDate(date, inSameDayAs: today) ? Theme.accent : Theme.ink2)
                    .layoutPriority(1)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .bottom) { RowDivider() }
            .contentShape(.rect)
        }
        .buttonStyle(PressableTileStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(CNDate.full(date))，\(day.title)，\(metadata)", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
        .accessibilityHint("查看日子详情")
        .accessibilityInputLabels([day.title])
    }

    private func subtitle(for day: Day, label: String) -> String {
        var parts = [label]
        if day.recurring { parts.append(String(localized: "每年", bundle: AppLocalization.bundle, locale: AppLocalization.locale)) }
        if day.lunar { parts.append(String(localized: "农历", bundle: AppLocalization.bundle, locale: AppLocalization.locale)) }
        return parts.joined(separator: " · ")
    }
}
