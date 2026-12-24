import SwiftUI

/// The third tab: a summary of the library, the categories, reminders and app settings.
struct MeView: View {
    @Environment(DayStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.currentDay) private var today
    @Environment(DeepLinkRouter.self) private var router
    @AppStorage(AppLocalization.languageKey, store: SharedStorage.defaults)
    private var language = AppLanguage.system
    @State private var showingLanguage = false
    @State private var showingWidgets = false
    @State private var showingData = false
    @State private var cloud = CloudLibrarySync.shared

    var body: some View {
        let infos = store.days.map { ($0, DayInfo.compute($0, today: today)) }
        let past = infos.filter { $0.1.isPast }
        let byCategory = store.daysByCategory(today: today)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MeStats(total: infos.count, upcoming: infos.count - past.count, past: past.count,
                        oldest: past.max(by: { $0.1.days < $1.1.days }))
                MeGroup {
                    NavigationLink(value: MeRoute.reminders) {
                        ReminderSettingsLabel()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("me.reminders")
                    MeDivider()
                    row(String(localized: "数据与同步", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                        value: settings.syncChoice == .localOnly
                            ? String(localized: "同步已关闭", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                            : cloud.attentionSummary,
                        valueColor: settings.syncChoice == .localOnly ? Theme.muted : Theme.danger,
                        identifier: "settings.data") { showingData = true }
                }

                sectionTitle(String(localized: "分类", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                MeCategoryGrid(byCategory: byCategory)

                MeGroup {
                    row(String(localized: "小组件", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                        identifier: "settings.widgets") { showingWidgets = true }
                    MeDivider()
                    row(String(localized: "语言", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                        value: language.displayName, identifier: "settings.language") { showingLanguage = true }
                }

                sectionTitle(String(localized: "关于", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                MeGroup {
                    MeRowLabel(title: String(localized: "版本", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                               value: SettingsView.version, showsChevron: false)
                    MeDivider()
                    link(String(localized: "隐私政策", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                         page: "privacy/", identifier: "settings.privacy")
                    MeDivider()
                    link(String(localized: "帮助与反馈", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                         page: "support/", identifier: "settings.support")
                }
                Text("开发者无法访问你的日子、照片和设置。如果你允许 iOS 备份时光，iCloud 设备备份可能包含本机数据。")
                    .font(Theme.sans(12))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        // The page passes under the title, which softens it as a navigation bar would.
        .safeAreaBar(edge: .top, spacing: 0) {
            NavHeader(title: String(localized: "我的", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
        .sheet(isPresented: $showingLanguage) { LanguageSettingsView() }
        .sheet(isPresented: $showingWidgets) { WidgetsPreviewView() }
        .sheet(isPresented: $showingData) { DataManagementView() }
        // A widget or reminder link opens its day on 日子; close the settings open here. A category
        // editor (categoryEditorHost) stays on top with its draft, and the day opens beneath it.
        .onChange(of: router.linkOpenCount) {
            showingLanguage = false
            showingWidgets = false
            showingData = false
        }
    }

    // MARK: Rows

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(Theme.sans(17, weight: .semibold, relativeTo: .headline))
            .foregroundStyle(Theme.ink)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ title: String, value: String? = nil,
                     valueColor: Color = Theme.muted, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            MeRowLabel(title: title, value: value, valueColor: valueColor)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    /// A page of the product site (`docs/`), opened at the app language's section.
    private func link(_ title: String, page: String, identifier: String) -> some View {
        Link(destination: SettingsView.siteURL(page)) {
            MeRowLabel(title: title, trailingSymbol: "arrow.up.right")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// Observe the schedule in the label itself, including a permission read after the link appears.
private struct ReminderSettingsLabel: View {
    private let manager = NotificationManager.shared

    var body: some View {
        MeRowLabel(title: String(localized: "提醒设置", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                   value: manager.scheduleSummary)
            .task { await manager.refresh() }
    }
}
