import SwiftUI

/// The postcard count and its unit, or 今天.
struct CountValue: View {
    let info: DayInfo
    let size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if info.isToday {
                Text("今天")
                    .font(Theme.serif(size * 0.62))
            } else {
                Text(info.days, format: .number)
                    .font(Theme.serif(size, weight: .medium))
                Text(String(localized: "countdown.days", defaultValue: "\(info.days)天", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                    .font(Theme.sans(14, weight: .medium))
            }
        }
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        // Far enough for a five-digit English count beside the hero's cover at XXXL on a 16e.
        .minimumScaleFactor(0.35)
    }
}
