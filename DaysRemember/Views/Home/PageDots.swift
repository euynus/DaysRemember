import SwiftUI

struct PageDots: View {
    let index: Int
    let count: Int
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(color.opacity(i == index ? 1 : 0.3))
                    .frame(width: i == index ? 12 : 4, height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}
