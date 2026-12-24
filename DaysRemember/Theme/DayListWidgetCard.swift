import SwiftUI
import WidgetKit

/// The days-list widget: the next few days, pinned first, with a category marker. Shared
/// by WidgetKit and the in-app gallery so previews use the real layout.
struct DayListWidgetCard: View {
    let days: [Day]
    /// A large widget lists six days, a medium one three.
    let large: Bool
    var today: Date = Today.date
    /// Category colours by day ID, custom categories included; missing ones use the system's.
    var colorTokens: [String: CategoryColorToken] = [:]
    @Environment(\.widgetRenderingMode) private var renderingMode

    nonisolated static func capacity(large: Bool) -> Int { large ? 6 : 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if days.isEmpty {
                DayWidgetEmptyState(selectionMissing: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForEach(days.prefix(Self.capacity(large: large))) { day in
                    Link(destination: DeepLink.url(forDayID: day.id)) { row(day) }
                        .overlay(alignment: .top) {
                            if renderingMode == .fullColor && day.id != days.first?.id {
                                Rectangle().fill(Theme.hairline).frame(height: 1)
                            }
                        }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // A widget has fixed physical bounds, unlike the surrounding app controls.
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private func row(_ day: Day) -> some View {
        let info = DayInfo.compute(day, today: today)
        let token = colorTokens[day.id] ?? CategoryDefinition.colorToken(for: day, in: CategoryDefinition.system)
        let ink = info.isPast ? Theme.memoryInk : token.color
        return HStack(spacing: 10) {
            Circle()
                .fill(ink)
                .frame(width: 6, height: 6)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(day.title)
                    .font(Theme.sans(large ? 15 : 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(CNDate.short(info.isPast ? day.date : info.displayDate))
                    .font(Theme.sans(11))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(info.isToday ? String(localized: "今天", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                     : info.days.formatted(.number.locale(AppLocalization.locale)))
                    .font(Theme.sans(info.isToday ? 16 : 21, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(info.isToday ? Theme.accent : Theme.ink)
                    .widgetAccentable()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !info.isToday {
                    Text(info.isPast
                         ? String(localized: "widget.daysAgoUnit", defaultValue: "天前", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                         : String(localized: "widget.daysLeftUnit", defaultValue: "天后", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                        .font(Theme.sans(10))
                        .foregroundStyle(Theme.ink2)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 34, maxHeight: large ? 56 : 50)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(day.title)，\(info.compactCountdownText)，\(CNDate.full(info.displayDate))",
                                   bundle: AppLocalization.bundle, locale: AppLocalization.locale))
    }
}
