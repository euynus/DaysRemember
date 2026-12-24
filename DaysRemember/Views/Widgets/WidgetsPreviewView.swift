import SwiftUI

struct WidgetsPreviewView: View {
    @Environment(\.currentDay) private var today
    @Environment(DayStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var size = WidgetsPreviewView.initialSize()
    @State private var lockScreen = false
    @State private var accessoryStyle: DayAccessoryWidget.Style = .rectangular
    @State private var selectedID: String?

    /// Allows `xcrun simctl launch ... --screen widgets --widget-size large` for screenshotting.
    private static func initialSize() -> DayWidgetCard.Size {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--widget-size"), i + 1 < args.count else { return .medium }
        switch args[i + 1] {
        case "small": return .small
        case "large": return .large
        default: return .medium
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("位置", selection: $lockScreen) {
                    Text("主屏幕").tag(false)
                    Text("锁定屏幕").tag(true)
                }
                .pickerStyle(.segmented)

                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(Theme.symbol(17))
                        .foregroundStyle(Theme.ink2)
                        .accessibilityHidden(true)
                    Picker("日子", selection: $selectedID) {
                        Text("置顶或最近的日子").tag(String?.none)
                        ForEach(store.days) { day in
                            Text(day.title).tag(Optional(day.id))
                        }
                        if let selectedID, !store.days.contains(where: { $0.id == selectedID }) {
                            Text("日子已删除").tag(Optional(selectedID))
                        }
                    }
                    .pickerStyle(.menu)
                    .lineLimit(1)
                    .accessibilityIdentifier("widgetPreviewDayPicker")
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .padding(.horizontal, 12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                if lockScreen {
                    Picker("样式", selection: $accessoryStyle) {
                        Text("圆形").tag(DayAccessoryWidget.Style.circular)
                        Text("矩形").tag(DayAccessoryWidget.Style.rectangular)
                        Text("行内").tag(DayAccessoryWidget.Style.inline)
                    }
                    .pickerStyle(.segmented)
                } else {
                    Picker("尺寸", selection: $size) {
                        Text("小").tag(DayWidgetCard.Size.small)
                        Text("中").tag(DayWidgetCard.Size.medium)
                        Text("大").tag(DayWidgetCard.Size.large)
                    }
                    .pickerStyle(.segmented)
                }

                preview.padding(.top, 8)
                if !lockScreen && size != .small {
                    listPreview.padding(.top, 8)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaBar(edge: .top, spacing: 0) {
            NavHeader(title: String(localized: "小组件预览", bundle: AppLocalization.bundle, locale: AppLocalization.locale), onClose: { dismiss() })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
    }

    @ViewBuilder
    private var preview: some View {
        let day = WidgetDay.resolve(in: store.days, selectedID: selectedID, today: today)
        if lockScreen {
            DayAccessoryWidget(day: day, style: accessoryStyle, today: today,
                               selectionMissing: selectedID != nil && day == nil)
                .frame(width: accessorySize.width, height: accessorySize.height)
                .accessibilityIdentifier("accessoryWidgetPreview")
                .frame(maxWidth: .infinity, minHeight: 178)
                .background(Theme.ink.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .environment(\.colorScheme, .dark)
        } else {
            homePreview {
                if let day {
                    DayWidgetCard(day: day, size: size, today: today,
                                  colorToken: store.category(for: day).colorToken)
                } else {
                    DayWidgetEmptyState(selectionMissing: selectedID != nil)
                }
            }
        }
    }

    private func homePreview<Card: View>(@ViewBuilder card: () -> Card) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return card()
            .frame(width: size == .small ? 160 : 320, height: size == .large ? 340 : 160)
            .background(Theme.bg)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Theme.hairline).allowsHitTesting(false) }
            .shadow(color: Theme.ink.opacity(0.07), radius: 10, y: 5)
    }

    /// The days-list widget, which lists the next few days rather than one.
    private var listPreview: some View {
        let large = size == .large
        let days = WidgetDay.list(in: store.days, today: today, limit: DayListWidgetCard.capacity(large: large))
        return VStack(spacing: 12) {
            Text("日子列表")
                .font(Theme.serif(18))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            homePreview {
                DayListWidgetCard(days: days, large: large, today: today,
                                  colorTokens: Dictionary(uniqueKeysWithValues: days.map { ($0.id, store.category(for: $0).colorToken) }))
            }
            .accessibilityIdentifier("listWidgetPreview")
        }
    }

    private var accessorySize: CGSize { Self.accessorySize(for: accessoryStyle) }

    /// The bounds a Lock Screen widget gets. In a smaller frame the layout drops the title or the
    /// date, so the preview would show a different widget from the one added.
    static func accessorySize(for style: DayAccessoryWidget.Style) -> CGSize {
        switch style {
        case .circular: return CGSize(width: 72, height: 72)
        case .rectangular: return CGSize(width: 160, height: 72)
        case .inline: return CGSize(width: 230, height: 20)
        }
    }
}
