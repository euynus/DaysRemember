import SwiftUI

/// The same illustrated paper is used by the feed, editor, detail, share image and widget.
struct PostcardArtwork: View {
    let style: PhotoStyle
    var standalone = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if style.assetName == "FlatFlowers" {
                Image("WestLake")
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height, alignment: .trailing)
                    .clipped()
            } else if standalone {
                Image(style.assetName)
                    .resizable()
                    .scaledToFit()
                    .padding(min(size.width, size.height) * 0.07)
                    .frame(width: size.width, height: size.height)
            } else {
                LinearGradient(colors: [Theme.bg, paper], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(alignment: .trailing) {
                        Image(style.assetName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: size.width * 0.49, height: size.height * 0.90)
                            .padding(.trailing, size.width * 0.025)
                    }
            }
        }
        // Clipping the landscape leaves its overflow tappable above and below a wide cover.
        .contentShape(.rect)
        .accessibilityHidden(true)
    }

    private var paper: Color {
        switch style {
        case .baby, .birthday, .sketchFamily, .companionship: Theme.notePink
        case .japan, .sketchTravel, .sketchSea, .sketchMountain, .mountains, .voyage: Theme.noteBlue
        case .camping, .garden: Theme.noteGreen
        case .home, .pet, .sketchLife, .homecoming: Theme.noteYellow
        default: Theme.notePeach
        }
    }
}
