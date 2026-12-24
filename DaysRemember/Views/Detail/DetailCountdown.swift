import SwiftUI

/// The big count, which a tap moves through days, weeks, months and hours, and its unit chips.
struct DetailCountdown: View {
    @Environment(\.currentDay) private var today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let day: Day
    let info: DayInfo
    /// Owned by the detail, which goes back to days when another day opens.
    @Binding var unit: CountdownUnit

    var body: some View {
        let countdownLabel = info.countdownText
        let other = info.isPast ? day.date : info.displayDate
        let breakdown = CountdownBreakdown.make(unit, between: today, and: other)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                guard !info.isToday else { return }
                let all = CountdownUnit.allCases
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                    unit = all[(all.firstIndex(of: unit)! + 1) % all.count]
                }
            } label: {
                Group {
                    if info.isToday {
                        Text("今天")
                            .font(Theme.serif(44, relativeTo: .largeTitle))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                    } else if dynamicTypeSize.isAccessibilitySize {
                        // The number gets a line of its own, so a long count shrinks to fit the width
                        // instead of being cut off beside its label and unit.
                        VStack(alignment: .leading, spacing: 2) {
                            CountLabel(info: info)
                            countNumber(breakdown)
                                .lineLimit(1)
                                .minimumScaleFactor(0.2)
                            Text(unitText(breakdown))
                                .font(Theme.sans(16, weight: .medium))
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            CountLabel(info: info)
                            countNumber(breakdown)
                            Text(unitText(breakdown))
                                .font(Theme.sans(16, weight: .medium))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Theme.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(countdownLabel)
            // In days the label already says the count; other units are read as the value.
            .accessibilityValue(info.isToday || unit == .days ? "" : "\(breakdown.value.formatted(.number.locale(AppLocalization.locale))) \(unitText(breakdown))")
            .accessibilityHint(info.isToday ? "" : String(localized: "轻点切换单位", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
            .accessibilityIdentifier("detail.countdown")
            if !info.isToday { unitPicker }
        }
        .padding(.horizontal, 4)
    }

    private func countNumber(_ breakdown: CountdownBreakdown) -> some View {
        Text(breakdown.value, format: .number)
            .font(Theme.serif(breakdown.value >= 1_000 ? 50 : 62, weight: .medium, relativeTo: .largeTitle))
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    private var unitPicker: some View {
        HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                Text("轻点数字切换")
                    .font(Theme.sans(12))
                    .foregroundStyle(Theme.muted)
                    .fixedSize()
                    .padding(.trailing, 8)
                Color.clear.frame(width: 0, height: 0)
            }
            Spacer(minLength: 0)
            ForEach(CountdownUnit.allCases, id: \.self) { value in
                Button { unit = value } label: {
                    Text(unitName(value))
                        .font(Theme.sans(13, weight: value == unit ? .semibold : .medium))
                        .foregroundStyle(value == unit ? Color.white : Theme.ink2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 7)
                        // The pill itself is at least 44pt wide, so the gaps between chips stay even.
                        .frame(minWidth: 44, minHeight: 30)
                        .background(value == unit ? Theme.ink : Theme.bg2, in: .rect(cornerRadius: 10))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .layoutPriority(1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(value == unit ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        // Fixed chips, like the editor's action bar, stop growing at XXXL.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func unitName(_ unit: CountdownUnit) -> String {
        switch unit {
        case .days: return String(localized: "detail.unit.days", defaultValue: "天", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        case .weeks: return String(localized: "detail.unit.weeks", defaultValue: "周", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        case .months: return String(localized: "detail.unit.months", defaultValue: "月", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        case .hours: return String(localized: "detail.unit.hours", defaultValue: "小时", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        }
    }

    /// The unit after the big number, with leftover days for weeks and months.
    private func unitText(_ breakdown: CountdownBreakdown) -> String {
        let rest = breakdown.remainderDays ?? 0
        switch unit {
        case .days:
            return String(localized: "countdown.days", defaultValue: "\(breakdown.value)天", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        case .weeks:
            return rest == 0 ? String(localized: "detail.weeksOnly", defaultValue: "周", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                : String(localized: "周 \(rest) 天", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        case .months:
            return rest == 0 ? String(localized: "detail.monthsOnly", defaultValue: "个月", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                : String(localized: "个月 \(rest) 天", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        case .hours:
            return String(localized: "detail.hoursUnit", defaultValue: "小时", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        }
    }
}
