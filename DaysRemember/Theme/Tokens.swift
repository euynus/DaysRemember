import SwiftUI

/// Shared light appearance palette and scalable typography.
enum Theme {
    // MARK: - Canvas and text
    static let bg = Color(hex: 0xFAF9F5)
    static let bg2 = Color(hex: 0xEFEEE8)
    static let card = Color(hex: 0xFFFFFF)
    static let ink = Color(hex: 0x232823)
    static let ink2 = Color(hex: 0x50574F)
    static let muted = Color(hex: 0x696C65)
    /// Vermilion marks selections and approaching dates.
    static let accent = Color(hex: 0xAD4938)
    /// Secondary text on a pastel card.
    static let onPastel = Color(hex: 0x232823, opacity: 0.7)

    /// Matches the paper of the bundled cover illustrations.
    static let coverPaper = Color(hex: 0xF7F8F5)
    static let postcardPaper = Color(hex: 0xFAEED9)

    static let hairline = Color(.sRGB, red: 21/255, green: 23/255, blue: 28/255, opacity: 0.08)
    static let hairlineStrong = Color(.sRGB, red: 21/255, green: 23/255, blue: 28/255, opacity: 0.14)

    // MARK: - Semantic colors
    /// 节气 and traditional festival labels.
    static let solarTerm = Color(hex: 0x356575)
    /// Errors and disabled permissions.
    static let danger = Color(hex: 0xB03134)
    /// Count-up days (已过) and written memories.
    static let memory = Color(hex: 0xE3EBE5)
    static let memoryInk = Color(hex: 0x315C4D)

    // MARK: - Category backgrounds (pastel cards)
    static let noteBlue = Color(hex: 0xDFEDEF)
    static let noteYellow = Color(hex: 0xF5EBCF)
    static let notePink = Color(hex: 0xF7E3DB)
    static let noteGreen = Color(hex: 0xE1EDDF)
    static let notePeach = Color(hex: 0xF7E8D8)

    // MARK: - Category accents (text and marks on the pastel)
    static let catLove = Color(hex: 0x9C443B)
    static let catFamily = Color(hex: 0x874D25)
    static let catTravel = Color(hex: 0x356575)
    static let catWork = Color(hex: 0x376549)
    static let catLife = Color(hex: 0x745718)

    // MARK: - Category palette (named tokens used by DayCategory / CategoryColorToken)
    // Token names are persisted in categories.v1 and must remain stable.
    static let rose = catLove
    static let roseSoft = notePink
    static let amber = catFamily
    static let amberSoft = notePeach
    static let dusty = catTravel
    static let dustySoft = noteBlue
    static let sage = catWork
    static let sageSoft = noteGreen
    static let terracotta = catLife
    static let terracottaSoft = noteYellow

    // MARK: - Fonts

    /// Use a bundled iOS serif for titles and display numbers, with the system CJK fallback.
    static func serif(_ size: CGFloat, weight: Font.Weight = .semibold,
                      relativeTo textStyle: Font.TextStyle = .title2) -> Font {
        .custom(weight == .bold || weight == .semibold ? "Baskerville-SemiBold" : "Baskerville",
                size: size, relativeTo: textStyle)
    }

    /// Bold sans stack: Inter → PingFang SC → system. Carries the headings, titles,
    /// meta rows, and the big tabular countdown numbers (use `.monospacedDigit()`).
    static func sans(_ size: CGFloat, weight: Font.Weight = .regular,
                     relativeTo textStyle: Font.TextStyle = .body) -> Font {
        // A custom font falls back to the system font if Inter isn't registered.
        .custom("Inter", size: size, relativeTo: textStyle).weight(weight)
    }

    /// SF Symbol size that follows Dynamic Type, at `size` points for the default text size.
    static func symbol(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.body.scaled(by: size / 17).weight(weight)
    }

}
