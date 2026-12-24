import SwiftUI

/// 保存 and 分享图片 under the card; stacked at accessibility sizes.
struct ShareActionBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// A save under way: 保存 shows its progress and waits, so a second tap can't save a second copy.
    var isSaving = false
    var onSave: () -> Void = {}
    var onShare: () -> Void = {}

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return layout {
            Button(action: onSave) {
                Label {
                    Text("保存")
                } icon: {
                    if isSaving { ProgressView() } else { Image(systemName: "square.and.arrow.down") }
                }
                    .font(Theme.sans(16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.card, in: shape)
                    .overlay { shape.strokeBorder(Theme.hairlineStrong) }
            }
            .buttonStyle(PressScale(scale: 0.97))
            .disabled(isSaving)
            Button(action: onShare) {
                Label("分享图片", systemImage: "square.and.arrow.up")
                    .font(Theme.sans(16, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.ink, in: shape)
            }
            .buttonStyle(PressScale(scale: 0.97))
        }
    }
}
