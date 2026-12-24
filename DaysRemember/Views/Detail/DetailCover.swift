import SwiftUI

/// Photos and illustrated postcards share an explicit height inside the detail scroll view.
struct DetailCover: View {
    let day: Day
    let tint: Color
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        tint
            .frame(height: dynamicTypeSize.isAccessibilitySize ? 180 : 288)
            .overlay {
                if day.photoData != nil {
                    PhotoTile(day: day, flat: true, cornerRadius: 0)
                } else {
                    PostcardArtwork(style: day.photo, standalone: true)
                }
            }
            .clipShape(.rect(cornerRadius: 20))
    }
}
