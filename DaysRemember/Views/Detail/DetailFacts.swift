import SwiftUI

/// Date, lunar date, repeat and reminder tiles.
struct DetailFacts: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let day: Day
    let info: DayInfo

    var body: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: columns, spacing: 8) {
            fact(String(localized: "日期", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                 String(localized: "\(CNDate.short(info.displayDate)) \(CNDate.weekday(info.displayDate))", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
            fact(String(localized: "农历", bundle: AppLocalization.bundle, locale: AppLocalization.locale), Lunar.fmt(info.displayDate))
            fact(String(localized: "重复", bundle: AppLocalization.bundle, locale: AppLocalization.locale), repeatText(day))
            fact(String(localized: "提醒", bundle: AppLocalization.bundle, locale: AppLocalization.locale), reminderText(day))
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(Theme.sans(12))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(Theme.sans(15, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
