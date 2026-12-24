import SwiftUI

struct HeroDayCard: View {
    @Environment(\.currentDay) private var today
    @Environment(DayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let day: Day
    var position: (index: Int, count: Int)? = nil
    var milestone: Milestone? = nil
    var onOpen: (Day) -> Void = { _ in }

    var body: some View {
        let info = DayInfo.compute(day, today: today)
        let category = store.category(for: day)
        let large = dynamicTypeSize.isAccessibilitySize
        Button { onOpen(day) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if day.pinned {
                        Image(systemName: "pin.fill").rotationEffect(.degrees(30))
                    }
                    Text(day.pinned ? String(localized: "置顶 · \(category.displayName)", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                         : info.isPast ? category.displayName
                         : String(localized: "下一个 · \(category.displayName)", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                        .lineLimit(large ? nil : 1)
                    Spacer(minLength: 4)
                    if let position {
                        PageDots(index: position.index, count: position.count, color: Theme.ink2)
                    }
                }
                .font(Theme.sans(12, weight: .semibold))
                .foregroundStyle(Theme.accent)

                Text(verbatim: day.title)
                    .font(Theme.serif(26, weight: .bold, relativeTo: .largeTitle))
                    .lineLimit(large ? nil : position == nil ? 2 : 1)
                    .minimumScaleFactor(large ? 1 : 0.75)
                    .padding(.trailing, large ? 0 : 100)
                    .padding(.top, 6)
                Text(DayCardText.heroDate(day, info: info))
                    .font(Theme.sans(13))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(large ? nil : 2)
                    .padding(.trailing, large ? 0 : 86)
                Spacer(minLength: 6)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if !info.isToday { CountLabel(info: info) }
                    CountValue(info: info, size: 56)
                }
                .padding(.trailing, large ? 0 : 110)
                if let milestone {
                    MilestoneProgress(milestone: milestone, ink: Theme.memoryInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.bg.opacity(0.92), in: .rect(cornerRadius: 10))
                }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Theme.ink)
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                if day.photoData != nil {
                    PhotoTile(day: day, flat: true, cornerRadius: 0, maximumPixelSize: 1024)
                } else {
                    PostcardArtwork(style: day.photo)
                }
                if large {
                    Theme.bg.opacity(0.88)
                } else {
                    let paper = day.photoData == nil ? Theme.postcardPaper : Theme.bg
                    let strength = day.photoData == nil ? 0.54 : 0.95
                    LinearGradient(colors: [paper.opacity(strength), .clear],
                                   startPoint: UnitPoint(x: 0.48, y: 0.5), endPoint: UnitPoint(x: 0.78, y: 0.5))
                }
            }
            .clipShape(.rect(cornerRadius: 20))
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(PressableTileStyle())
        .accessibilityLabel(DayCardText.heroAccessibilityLabel(day, info: info, milestone: milestone))
        .accessibilityHint("长按可置顶、编辑或分享")
        .accessibilityIdentifier(info.isPast ? "pastHero.\(day.id)" : "upcomingDay.\(day.id)")
    }
}
