import SwiftUI

/// The next reminder the system will deliver, or why there is none.
@MainActor
struct ReminderPreviewCard: View {
    @Environment(DayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let manager = NotificationManager.shared
    /// Asks for permission, while it hasn't been decided, and reschedules.
    var onEnable: () -> Void = {}

    var body: some View {
        let next = NotificationManager.canDeliver(manager.authorizationStatus) ? manager.pendingReminders.first : nil
        let day = next?.dayID.flatMap { id in store.days.first { $0.id == id } }
        return HStack(alignment: .center, spacing: 14) {
            if let day, !dynamicTypeSize.isAccessibilitySize {
                CoverArt(day: day, photoCornerRadius: 14, maximumPixelSize: 256, decodesAsynchronously: true)
                    .frame(width: 60, height: 60)
                    .background(store.category(for: day).tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 12) {
                if next != nil {
                    Label("下一条提醒", systemImage: "bell.badge")
                        .font(Theme.sans(12))
                        .foregroundStyle(Theme.accent)
                }
                Text(next?.request.content.body ?? manager.scheduleSummary)
                    .font(Theme.serif(19))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Theme.ink)
                if let next {
                    Text(next.date, format: reminderDateFormat)
                        .font(Theme.sans(12))
                        .foregroundStyle(Theme.ink2)
                }
                if manager.authorizationStatus == .notDetermined {
                    Button("启用通知", systemImage: "bell") {
                        onEnable()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.ink)
                    .foregroundStyle(.white)
                    .controlSize(.large)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var reminderDateFormat: Date.FormatStyle {
        Date.FormatStyle(date: .abbreviated, time: .shortened, locale: AppLocalization.locale,
                         calendar: CNDate.calendar, timeZone: CNDate.calendar.timeZone)
    }
}

extension NotificationManager {
    var scheduleSummary: String {
        guard let status = authorizationStatus else { return String(localized: "正在读取系统提醒…", bundle: AppLocalization.bundle, locale: AppLocalization.locale) }
        if status == .notDetermined { return String(localized: "尚未授权通知", bundle: AppLocalization.bundle, locale: AppLocalization.locale) }
        if status == .denied { return String(localized: "通知权限已关闭", bundle: AppLocalization.bundle, locale: AppLocalization.locale) }
        if NotificationManager.canDeliver(status), !pendingReminders.isEmpty {
            return String(localized: "系统已安排 \(pendingReminders.count) 条提醒", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        }
        return NotificationManager.canDeliver(status)
            ? String(localized: "暂未安排提醒", bundle: AppLocalization.bundle, locale: AppLocalization.locale) : String(localized: "暂时无法确认通知权限", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
    }
}
