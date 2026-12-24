import SwiftUI

struct SharePostcard: View {
    let day: Day
    let info: DayInfo
    let template: ShareCardView.Template
    var includeNote = false
    /// In a fixed-height (3:4) card, covers and spacing absorb the remaining height.
    var fillsHeight = false
    /// The day's stationery colours; plain values, since an image render has no store.
    var tint: Color = Theme.noteBlue
    var ink: Color = Theme.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if template == .polaroid { flexibleCover(height: 192) }
            VStack(alignment: .leading, spacing: fillsHeight ? 12 : 16) {
                HStack(spacing: 10) {
                    Text("时光")
                        .font(Theme.serif(13))
                        .foregroundStyle(ink)
                        .fixedSize(horizontal: true, vertical: false)
                    Rectangle().fill(ink.opacity(0.20)).frame(height: 1)
                    Text(CNDate.full(info.displayDate))
                        .foregroundStyle(Theme.ink2)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                }
                .font(Theme.sans(11, weight: .medium))
                switch template {
                case .polaroid:
                    title
                    countdown
                    note
                case .note:
                    title
                    note
                    flexibleCover(height: 134)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    countdown
                case .minimal:
                    title
                    if fillsHeight { Spacer(minLength: 0) }
                    countdown.padding(.vertical, fillsHeight ? 8 : 28)
                    note
                    if fillsHeight { Spacer(minLength: 0) }
                case .collage:
                    HStack(alignment: .center, spacing: 18) {
                        cover.frame(width: 108)
                            .frame(minHeight: fillsHeight ? 120 : 210, maxHeight: fillsHeight ? .infinity : 210)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 16) {
                            title
                            countdown
                        }
                    }
                    note
                }
            }
            .padding(22)
            // Text keeps its size; a flexible cover takes whatever height is left.
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// The narrow collage column keeps a whole illustration. Wide covers use the journal landscape.
    @ViewBuilder
    private var cover: some View {
        if day.photoData != nil {
            PhotoTile(day: day, flat: true, cornerRadius: 0)
        } else if template == .collage {
            FlatCover(style: day.photo)
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(tint)
        } else {
            PostcardArtwork(style: day.photo, standalone: true).background(tint)
        }
    }

    /// Fixed height in a natural card; in a 3:4 card the cover takes whatever height is left.
    @ViewBuilder
    private func flexibleCover(height: CGFloat) -> some View {
        if fillsHeight {
            cover.frame(minHeight: 100, maxHeight: .infinity)
        } else {
            cover.frame(height: height)
        }
    }

    private var title: some View {
        Text(verbatim: day.title)
            .font(Theme.serif(template == .collage ? 21 : 24, weight: .bold))
            .foregroundStyle(Theme.ink)
            .lineLimit(fillsHeight ? 3 : nil)
            .fixedSize(horizontal: false, vertical: !fillsHeight)
            .layoutPriority(1)
    }

    private var countdown: some View {
        let countdownLabel = info.countdownText
        let layout = template == .collage
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return layout {
            Text(info.isToday ? String(localized: "今天", bundle: AppLocalization.bundle, locale: AppLocalization.locale) : info.days.formatted(.number.locale(AppLocalization.locale)))
                .font(Theme.serif(info.isToday ? 34 : template == .minimal ? 104 : 58, weight: .medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.35)
            if !info.isToday {
                Text(info.countdownUnit)
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.ink2)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(countdownLabel)
        .layoutPriority(1)
    }

    @ViewBuilder
    private var note: some View {
        if includeNote && !day.note.isEmpty {
            Text(verbatim: day.note)
                .font(Theme.serif(15, weight: .regular, relativeTo: .body))
                .lineSpacing(5)
                .foregroundStyle(Theme.ink2)
                .lineLimit(fillsHeight ? 4 : nil)
                .fixedSize(horizontal: false, vertical: !fillsHeight)
                .layoutPriority(1)
        }
    }
}
