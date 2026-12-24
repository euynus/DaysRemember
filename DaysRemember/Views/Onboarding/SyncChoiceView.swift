import SwiftUI

/// Says what iCloud sync uploads before anything is, and explains the separate device backup setting.
/// The last step of onboarding.
struct SyncChoiceView: View {
    var onChoose: (SyncChoice) -> Void
    /// One width for every symbol, so the lines of text start together.
    @ScaledMetric(relativeTo: .body) private var symbolWidth: CGFloat = 28

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "icloud")
                    .font(Theme.symbol(34, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("要用 iCloud 同步吗？")
                    .font(Theme.serif(29, weight: .bold, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                RowDivider()
                VStack(alignment: .leading, spacing: 20) {
                    point("tray.full", String(localized: "开启同步后，日子、分类、照片、笔记、地点与提醒设置将在你的设备间保持一致。", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                    point("lock.icloud", String(localized: "数据加密保存在你个人的 iCloud 私有空间中，由 Apple 存储与传输，开发者无法访问。", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                    point("iphone", String(localized: "「仅本机使用」会关闭时光的跨设备同步。如果你允许 iOS 备份时光，iCloud 设备备份仍可能包含本机数据。", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                    point("gearshape", String(localized: "你随时可以在「我的 › 数据与同步」中更改设置，或管理云端数据。", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                PillButton(title: String(localized: "使用 iCloud 同步", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                           fill: true, height: 56) { onChoose(.iCloud) }
                    .accessibilityIdentifier("syncChoice.iCloud")
                PillButton(title: String(localized: "仅本机使用", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                           style: .ghost, fill: true, height: 56) { onChoose(.localOnly) }
                    .accessibilityIdentifier("syncChoice.localOnly")
            }
            .frame(maxWidth: 520)
            .padding(20)
            .background(Theme.bg)
        }
        .background(Theme.bg)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
                .font(Theme.sans(15))
                .foregroundStyle(Theme.ink2)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .font(Theme.symbol(18, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: symbolWidth)
        }
    }
}
