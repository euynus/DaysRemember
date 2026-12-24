import SwiftUI

struct OnboardingView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.currentDay) private var today
    /// Ends with the sync choice, which starts iCloud sync before the tabs ask whether it is downloading.
    var onFinish: (SyncChoice) -> Void = { _ in }
    @State private var choosingSync = false

    var body: some View {
        if choosingSync {
            SyncChoiceView(onChoose: onFinish)
        } else {
            welcome
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack(spacing: 12) {
                    Label("时光", systemImage: "sun.horizon")
                        .font(Theme.serif(21, weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if dynamicTypeSize <= .large {
                        Text(CNDate.full(today))
                            .font(Theme.sans(13, weight: .medium))
                            .foregroundStyle(Theme.muted)
                    }
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    PostcardArtwork(style: .systemDefault, standalone: true)
                        .aspectRatio(1.24, contentMode: .fit)
                        .clipShape(.rect(cornerRadius: 20))
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("值得记住的每一天")
                        .font(Theme.serif(32, weight: .bold, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("未来的满怀期待，走过的温柔回望。")
                        .font(Theme.sans(16))
                        .lineSpacing(4)
                        .foregroundStyle(Theme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom) {
            PillButton(title: String(localized: "开始记录", bundle: AppLocalization.bundle, locale: AppLocalization.locale), trailingSystemName: "arrow.right", fill: true, height: 56) { choosingSync = true }
                .frame(maxWidth: 520)
                .padding(20)
                .background(Theme.bg)
        }
        .background(Theme.bg)
    }
}
