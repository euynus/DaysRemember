import SwiftUI

/// A brief look back at the library. The whole card opens all days.
struct MeStats: View {
    let total: Int
    let upcoming: Int
    let past: Int
    let oldest: (day: Day, info: DayInfo)?

    var body: some View {
        NavigationLink(value: CategoryRoute.all) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("\(total) 个日子")
                        .font(Theme.sans(14, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                if let oldest {
                    Text("记得最久的是「\(oldest.day.title)」，已经 \(oldest.info.days) 天。")
                        .font(Theme.serif(20))
                        .lineSpacing(5)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 20) { counts }
                    VStack(alignment: .leading, spacing: 6) { counts }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(PressableTileStyle())
        .accessibilityIdentifier("me.allDays")
    }

    @ViewBuilder private var counts: some View {
        count(upcoming, label: String(localized: "home.face.upcoming", defaultValue: "将至", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
        count(past, label: String(localized: "home.face.past", defaultValue: "已过", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
    }

    private func count(_ value: Int, label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label).foregroundStyle(Theme.muted)
            Text(value, format: .number)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
        .font(Theme.sans(13))
    }
}
