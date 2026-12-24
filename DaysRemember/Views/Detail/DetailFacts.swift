import SwiftUI

/// A compact, ruled list of the day's facts.
struct DetailFacts: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let day: Day
    let info: DayInfo
    let category: CategoryDefinition

    var body: some View {
        VStack(spacing: 0) {
            fact(String(localized: "record.category", defaultValue: "分类", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                 category.displayName)
            RowDivider()
            fact(String(localized: "农历", bundle: AppLocalization.bundle, locale: AppLocalization.locale), Lunar.fmt(info.displayDate))
            RowDivider()
            fact(String(localized: "重复", bundle: AppLocalization.bundle, locale: AppLocalization.locale), repeatText(day))
            RowDivider()
            fact(String(localized: "提醒", bundle: AppLocalization.bundle, locale: AppLocalization.locale), reminderText(day))
        }
        .padding(.horizontal, 4)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text(label)
                .font(Theme.sans(14))
                .foregroundStyle(Theme.muted)
                .layoutPriority(1)
            if !stacked { Spacer(minLength: 0) }
            Text(value)
                .font(Theme.sans(15, weight: .medium))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(stacked ? .leading : .trailing)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func repeatText(_ day: Day) -> String {
        guard info.anniversaryNumber != nil else { return String(localized: "不重复", bundle: AppLocalization.bundle, locale: AppLocalization.locale) }
        return day.lunar ? String(localized: "每年 · 按农历", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
            : String(localized: "每年", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
    }

    private func reminderText(_ day: Day) -> String {
        let summary = Day.reminderSummary(for: day.reminderOffsets)
        guard let time = day.reminderTime, day.reminderOffsets != [] else { return summary }
        return summary + " · " + CNDate.time(hour: time.hour, minute: time.minute)
    }
}
