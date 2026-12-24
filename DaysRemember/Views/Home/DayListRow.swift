import SwiftUI

/// The monthly list uses the thumbnail column for the occurrence's day and weekday.
struct DayListRow: View {
    @Environment(\.currentDay) private var today
    @Environment(DayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let day: Day
    var monthly = false
    var onOpen: (Day) -> Void = { _ in }

    var body: some View {
        let info = DayInfo.compute(day, today: today)
        let category = store.category(for: day)
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                           : AnyLayout(HStackLayout(spacing: 12))
        Button { onOpen(day) } label: {
            layout {
                if !large {
                    leading(info, category: category)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        if day.pinned {
                            Image(systemName: "pin.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.accent)
                        }
                        Text(verbatim: day.title)
                            .font(Theme.sans(16, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(large ? nil : 2)
                    }
                    HStack(spacing: 6) {
                        if monthly {
                            Circle().fill(category.tintInk).frame(width: 7, height: 7)
                        }
                        Text(metadata(info, category: category))
                            .font(Theme.sans(13))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(large ? nil : 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                countdown(info)
                    .layoutPriority(1)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(PressableTileStyle())
        .accessibilityLabel(DayCardText.accessibilityLabel(day, info: info))
        .accessibilityValue(Text(verbatim: CNDate.full(info.displayDate) + " · " + category.displayName))
        .accessibilityHint("长按可置顶、编辑或分享")
        .accessibilityIdentifier("dayRow.\(day.id)")
    }

    @ViewBuilder
    private func leading(_ info: DayInfo, category: CategoryDefinition) -> some View {
        if monthly {
            let date = info.displayDate
            let calendar = CNDate.calendar
            VStack(spacing: 1) {
                Text(calendar.component(.day, from: date), format: .number)
                    .font(Theme.sans(22, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(date.formatted(Date.FormatStyle(locale: AppLocalization.locale, calendar: calendar,
                                                     timeZone: calendar.timeZone).weekday(.abbreviated)))
                    .font(Theme.sans(12))
                    .foregroundStyle(Theme.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: 46)
        } else {
            CoverArt(day: day, photoCornerRadius: 14, maximumPixelSize: 192, decodesAsynchronously: true)
                .padding(day.photoData == nil ? 3 : 0)
                .frame(width: 46, height: 46)
                .background(category.tint, in: .rect(cornerRadius: 14))
        }
    }

    private func metadata(_ info: DayInfo, category: CategoryDefinition) -> String {
        guard monthly else { return DayCardText.meta(day, info: info, category: category) }
        let date = dynamicTypeSize.isAccessibilitySize ? CNDate.full(info.displayDate) : nil
        return [date, category.displayName, day.lunar ? Lunar.fmt(info.displayDate) : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func countdown(_ info: DayInfo) -> some View {
        let soon = !info.isPast && info.days <= 14
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            if info.isToday {
                Text("今天").font(Theme.sans(17, weight: .semibold))
            } else {
                Text(info.days, format: .number)
                    .font(Theme.sans(22, weight: .semibold))
                    .monospacedDigit()
                Text(info.countdownUnit)
                    .font(Theme.sans(12))
                    .foregroundStyle(soon ? Theme.accent : Theme.muted)
            }
        }
        .foregroundStyle(soon ? Theme.accent : Theme.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.65)
    }
}
