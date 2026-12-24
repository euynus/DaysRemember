import SwiftUI

/// The draft as it would look on the feed; a photo cover can be dragged to reframe it.
struct DayEditorPreview: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.currentDay) private var today
    let title: String
    let date: Date
    let recurring: Bool
    let solar: Bool
    let photo: PhotoStyle
    let photoData: Data?
    @Binding var coverFocusX: Double
    @Binding var coverFocusY: Double
    let tint: Color
    @State private var dragStartX: Double?
    @State private var dragStartY: Double?

    var body: some View {
        Group {
            if photoData == nil {
                summary
            } else {
                PhotoTile(style: photo, imageData: photoData,
                          focusX: coverFocusX, focusY: coverFocusY,
                          flat: true, cornerRadius: 18)
                    .frame(height: 200)
            }
        }
            .clipShape(.rect(cornerRadius: 18))
            // Lists and square widgets crop a photo narrower than this preview does, so a sideways
            // drag can change only them; the inset shows that crop.
            .overlay(alignment: .bottomTrailing) {
                if photoData != nil {
                    PhotoTile(style: photo, imageData: photoData, focusX: coverFocusX, focusY: coverFocusY,
                              flat: true, cornerRadius: 3, maximumPixelSize: 256)
                        .frame(width: 44, height: 51)
                        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white, lineWidth: 2) }
                        .padding(14)
                        .allowsHitTesting(false)
                }
            }
            // Only a photo can be reframed; otherwise the preview must not swallow scrolling.
            .gesture(focusDrag, including: photoData != nil ? .all : .subviews)
            .modifier(CoverFramingAccessibility(hasPhoto: photoData != nil, x: $coverFocusX, y: $coverFocusY))
    }

    /// The day as it would look on the feed, from the current draft.
    private var summary: some View {
        let draft = Day(id: "editor-preview", title: title, date: date, recurring: recurring,
                        lunar: !solar, category: .life, photo: photo)
        let info = DayInfo.compute(draft, today: today)
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let previewDate = recurring ? String(localized: "\(CNDate.short(info.displayDate)) · 每年", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                                    : CNDate.full(info.displayDate)
        let spokenTitle = name.isEmpty ? String(localized: "给这一天起个名字", bundle: AppLocalization.bundle, locale: AppLocalization.locale) : name
        return VStack(alignment: .leading, spacing: 5) {
            if !name.isEmpty {
                Text(verbatim: name)
                    .font(Theme.serif(20, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
            Text(previewDate)
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.onPastel)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if !info.isToday { CountLabel(info: info) }
                CountValue(info: info, size: 42)
            }
        }
        .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 0 : 104)
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 136, alignment: .leading)
        .background {
            if !dynamicTypeSize.isAccessibilitySize {
                PostcardArtwork(style: photo)
                    .overlay {
                        LinearGradient(colors: [tint, tint.opacity(0.86), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                    }
            } else {
                tint
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [spokenTitle, previewDate, info.countdownText].joined(separator: ", ")))
    }

    private var focusDrag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard photoData != nil else { return }
                if dragStartX == nil {
                    dragStartX = coverFocusX
                    dragStartY = coverFocusY
                }
                let startX = dragStartX ?? coverFocusX
                let startY = dragStartY ?? coverFocusY
                coverFocusX = clamp(startX - Double(value.translation.width / 200))
                coverFocusY = clamp(startY - Double(value.translation.height / 200))
            }
            .onEnded { _ in
                dragStartX = nil
                dragStartY = nil
            }
    }

    private func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}
