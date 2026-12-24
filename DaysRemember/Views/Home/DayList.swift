import SwiftUI

struct DayList: View {
    @Environment(\.currentDay) private var today
    let days: [Day]
    var monthly = false
    var onOpen: (Day) -> Void = { _ in }

    var body: some View {
        LazyVStack(spacing: 0) {
            if monthly {
                ForEach(HomeMonth.sections(days, today: today)) { month in
                    monthHeader(month.id)
                    rows(month.days)
                }
            } else {
                rows(days)
            }
        }
    }

    private func rows(_ entries: [Day]) -> some View {
        ForEach(entries) { day in
            DayListRow(day: day, monthly: monthly, onOpen: onOpen)
                .dayContextMenu(day: day)
                .overlay(alignment: .top) {
                    if day.id != entries.first?.id { RowDivider() }
                }
        }
    }

    private func monthHeader(_ date: Date) -> some View {
        let calendar = CNDate.calendar
        let format = Date.FormatStyle(locale: AppLocalization.locale, calendar: calendar, timeZone: calendar.timeZone)
            .year().month(.wide)
        return HStack(spacing: 12) {
            Text(date.formatted(format))
                .font(Theme.sans(14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            RowDivider()
        }
        .padding(.vertical, 8)
    }
}

/// The feed already separates past and future. In both, the nearest occurrence comes first.
/// Stable sorting keeps the feed's pin order for events on the same date.
struct HomeMonth: Identifiable {
    let id: Date
    var days: [Day]

    static func sections(_ days: [Day], today: Date) -> [HomeMonth] {
        let entries = days.map { ($0, DayInfo.compute($0, today: today)) }
            .sorted { $0.1.days < $1.1.days }
        var result: [HomeMonth] = []
        for (day, info) in entries {
            let start = CNDate.calendar.dateInterval(of: .month, for: info.displayDate)?.start ?? info.displayDate
            if result.last?.id == start {
                result[result.count - 1].days.append(day)
            } else {
                result.append(HomeMonth(id: start, days: [day]))
            }
        }
        return result
    }
}
