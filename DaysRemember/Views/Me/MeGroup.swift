import SwiftUI

/// A group of settings on the paper canvas.
struct MeGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
            MeDivider()
        }
    }
}
