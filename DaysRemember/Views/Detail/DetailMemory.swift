import SwiftUI

/// The day's note and place, or a prompt to write them.
struct DetailMemory: View {
    let day: Day
    var onWrite: () -> Void = {}

    var body: some View {
        let note = day.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let location = day.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if note.isEmpty && location.isEmpty {
            Button { onWrite() } label: {
                Label("写下关于这一天的记忆", systemImage: "square.and.pencil")
                    .font(Theme.sans(15, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .padding(.horizontal, 4)
                    .contentShape(.rect)
            }
            .buttonStyle(PressableTileStyle())
            .accessibilityIdentifier("detail.writeMemory")
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("记忆")
                    .font(Theme.sans(13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityAddTraits(.isHeader)
                if !note.isEmpty {
                    Text(verbatim: note)
                        .font(Theme.serif(18, weight: .regular, relativeTo: .body))
                        .lineSpacing(7)
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                if !location.isEmpty {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(Theme.sans(13))
                        .foregroundStyle(Theme.ink2)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { RowDivider() }
            .overlay(alignment: .bottom) { RowDivider() }
        }
    }
}
