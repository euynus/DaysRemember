import SwiftUI

enum HomeLayout: String {
    static let preferenceKey = "home.layout.v1"
    case postcard, monthly
}

struct HomeFacePicker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var face: HomeFace
    @Binding var layout: HomeLayout
    let upcoming: Int
    let past: Int

    var body: some View {
        HStack(spacing: 18) {
            faceButton(.upcoming, title: "home.face.upcoming", count: upcoming, spoken: "将至 · \(upcoming)")
            faceButton(.past, title: "home.face.past", count: past, spoken: "已过 · \(past)")
            Spacer(minLength: 0)
            Button {
                layout = layout == .postcard ? .monthly : .postcard
            } label: {
                Image(systemName: layout == .postcard ? "list.bullet" : "photo.on.rectangle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(layout == .postcard ? Text("切换到按月清单") : Text("切换到纪念明信片"))
            .accessibilityIdentifier("home.layout")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func faceButton(_ value: HomeFace, title: LocalizedStringKey, count: Int, spoken: LocalizedStringKey) -> some View {
        let selected = face == value
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { face = value }
        } label: {
            HStack(alignment: .top, spacing: 4) {
                Text(title)
                    .font(Theme.sans(selected ? 26 : 18, weight: selected ? .bold : .medium, relativeTo: .title2))
                    .foregroundStyle(selected ? Theme.ink : Theme.muted)
                Text(count, format: .number)
                    .font(Theme.sans(12, weight: .medium))
                    .foregroundStyle(selected ? Theme.accent : Theme.muted)
                    .padding(.top, 2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(spoken))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("home.face.\(value.rawValue)")
    }
}
