import SwiftUI
import TipKit

/// 将至: a pager of the pinned and nearest days, a day that just recurred, then the rest of the days ahead.
struct UpcomingFace: View {
    @Environment(DayStore.self) private var store
    @Environment(\.currentDay) private var today
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let days: [Day]
    /// Owned by the feed, so the pager keeps its page while 已过 is shown.
    @Binding var heroPage: String?
    let heroHeight: CGFloat
    var onOpen: (Day) -> Void = { _ in }

    var body: some View {
        if days.isEmpty {
            FeedEmptyState(title: String(localized: "没有将至的日子", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                           symbol: "sun.max",
                           detail: String(localized: "未来的日程与每年重复的纪念日，都会在这里为你倒数。", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
        } else {
            // The feed already puts pinned days first, then the nearest dates.
            let heroes = Array(days.prefix(5))
            heroPager(heroes)
            TipView(DayMenuTip())
                .tint(Theme.accent)
            if let recent = recentOccurrence {
                RecentOccurrenceBanner(day: recent.day, occurrence: recent.occurrence, onOpen: onOpen)
                    .dayContextMenu(day: recent.day)
            }
            let activePage = dynamicTypeSize.isAccessibilitySize ? nil : heroPage
            let featured = heroes.first { $0.id == activePage } ?? heroes.first
            let rest = days.filter { $0.id != featured?.id }
            if !rest.isEmpty {
                FeedSectionTitle(title: String(localized: "接下来", bundle: AppLocalization.bundle, locale: AppLocalization.locale), count: rest.count)
                DayList(days: rest, onOpen: onOpen)
            }
        }
    }

    @ViewBuilder
    private func heroPager(_ heroes: [Day]) -> some View {
        if dynamicTypeSize.isAccessibilitySize || heroes.count == 1 {
            if let first = heroes.first {
                HeroDayCard(day: first, onOpen: onOpen)
                    .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? nil : heroHeight)
                    .dayContextMenu(day: first)
            }
        } else {
            // Search or a face switch can hide the pager while its selected day disappears.
            let ids = heroes.map(\.id)
            TabView(selection: Binding(get: {
                heroPage.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
            }, set: { heroPage = $0 })) {
                ForEach(heroes.enumerated(), id: \.element.id) { index, day in
                    HeroDayCard(day: day, position: (index, heroes.count), onOpen: onOpen)
                        .dayContextMenu(day: day)
                        .tag(Optional(day.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: heroHeight)
            .onChange(of: ids, initial: true) { _, ids in
                if let page = heroPage, !ids.contains(page) { heroPage = nil }
            }
        }
    }

    /// The most recent recurring day that passed within the last week.
    private var recentOccurrence: (day: Day, occurrence: RecentOccurrence)? {
        store.days
            .compactMap { day in RecentOccurrence.of(day, today: today).map { (day, $0) } }
            .min { $0.1.daysAgo < $1.1.daysAgo }
    }
}
