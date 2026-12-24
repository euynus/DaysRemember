import SwiftUI
import WidgetKit

/// Shared by WidgetKit and the in-app gallery so previews use the real layout.
struct DayWidgetCard: View {
    enum Size { case small, medium, large }
    let day: Day
    let size: Size
    var today: Date = Today.date
    /// The day's category colour; nil resolves it from the system categories alone.
    var colorToken: CategoryColorToken? = nil
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var info: DayInfo { DayInfo.compute(day, today: today) }

    var body: some View {
        let landscape = day.photoData == nil && renderingMode == .fullColor
        return Group {
            switch size {
            case .small:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .top, spacing: 4) {
                        date
                        Spacer(minLength: 0)
                        cover
                            .frame(width: 48, height: 48)
                    }
                    Spacer(minLength: 0)
                    title
                    countdown
                }
            case .medium:
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) { eyebrow; date }
                        title
                        Spacer(minLength: 0)
                        countdown
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if landscape {
                        Spacer(minLength: 0).frame(width: 96)
                    } else {
                        cover.frame(width: 104)
                    }
                }
            case .large:
                VStack(alignment: .leading, spacing: 9) {
                    HStack { eyebrow; Spacer(); date }
                    if landscape {
                        PostcardArtwork(style: day.photo, standalone: true)
                            .background(Theme.bg2)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        cover
                    }
                    title
                    countdown
                }
            }
        }
        .padding(size == .small ? 13 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Tinted, clear and StandBy modes remove the container background and draw the rest in one
        // tint by opacity, so an opaque card of its own would be a solid block there.
        .background {
            if renderingMode == .fullColor {
                if landscape && size == .medium {
                    PostcardArtwork(style: day.photo)
                } else {
                    Theme.bg
                }
            }
        }
        // A widget has fixed physical bounds, unlike the surrounding app controls.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var categoryInk: Color {
        if info.isPast { return Theme.memoryInk }
        let token = colorToken ?? CategoryDefinition.colorToken(for: day, in: CategoryDefinition.system)
        return token.color
    }

    /// Compact and monochrome surfaces keep the selected illustration on transparent paper.
    @ViewBuilder
    private var cover: some View {
        if day.photoData != nil {
            photo
        } else {
            Image(day.photo.assetName)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var photo: some View {
        // WidgetKit archives the source bitmap, not just the displayed frame.
        var tile = PhotoTile(day: day, flat: true, cornerRadius: 14)
        tile.maximumPixelSize = size == .small ? 512 : 720
        return tile
    }

    private var eyebrow: some View {
        Text(info.isToday ? String(localized: "就是今天", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
             : info.isPast ? String(localized: "时光记忆", bundle: AppLocalization.bundle, locale: AppLocalization.locale) : String(localized: "即将到来", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
            .font(Theme.sans(11, weight: .semibold))
            .foregroundStyle(categoryInk)
            .lineLimit(1)
            .widgetAccentable()
    }

    private var title: some View {
        Text(day.title)
            .font(Theme.serif(size == .small ? 16 : size == .medium ? 19 : 23, weight: .bold))
            .foregroundStyle(Theme.ink)
            .lineLimit(size == .small ? 1 : 2)
            .minimumScaleFactor(0.7)
    }

    private var countdown: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(info.isToday ? String(localized: "今天", bundle: AppLocalization.bundle, locale: AppLocalization.locale) : info.days.formatted(.number.locale(AppLocalization.locale)))
                .font(Theme.serif(info.isToday ? 26 : size == .small ? 38 : size == .medium ? 44 : 54, weight: .medium))
                .foregroundStyle(Theme.ink)
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            if !info.isToday {
                Text(info.isPast
                     ? String(localized: "widget.daysAgoUnit", defaultValue: "天前", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                     : String(localized: "widget.daysLeftUnit", defaultValue: "天后", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                    .font(Theme.sans(11))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    /// Always at its full width: beside the eyebrow, WidgetKit could leave the row's spacer the
    /// room the date needed and cut it to 「1月…」, though the row had space to spare.
    private var date: some View {
        Text(CNDate.short(info.isPast ? day.date : info.displayDate))
            .font(Theme.sans(11, weight: .medium))
            .foregroundStyle(size == .small ? categoryInk : Theme.ink2)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var accessibilitySummary: String {
        let info = self.info
        let countdown = info.compactCountdownText
        return String(localized: "\(day.title)，\(countdown)，\(CNDate.full(info.displayDate))", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
    }
}
