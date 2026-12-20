import Foundation

/// A widget link: `daysremember://day/<id>` opens that day and `daysremember://new` starts a new
/// one; any other link in the scheme, such as the empty widget's `daysremember://home`, returns to 日子.
enum DeepLink: Equatable {
    case day(String), newDay, home

    init?(_ url: URL) {
        guard url.scheme == "daysremember" else { return nil }
        if url.host() == "new" { self = .newDay; return }
        // Remove the slash before decoding: a leading combining mark in the ID
        // would otherwise form one Swift Character with the slash.
        guard url.host() == "day", let id = url.path(percentEncoded: true).dropFirst().removingPercentEncoding,
              !id.isEmpty else { self = .home; return }
        self = .day(id)
    }

    static func url(forDayID id: String) -> URL {
        URL(string: "daysremember://day/")!.appending(component: id, directoryHint: .notDirectory)
    }
}
