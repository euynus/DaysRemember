import XCTest
@testable import DaysRemember

final class HomeOpeningTests: XCTestCase {
    private func day(_ id: String, pinned: Bool = false) -> Day {
        Day(id: id, title: id, date: Date(timeIntervalSince1970: 1_700_000_000), category: .life, photo: .home,
            pinned: pinned)
    }

    func testTheFeedOpensOnThePinnedDaysFace() {
        XCTAssertEqual(HomeFace.opening(upcoming: [day("ahead")], past: [day("behind", pinned: true)]), .past)
        XCTAssertEqual(HomeFace.opening(upcoming: [day("ahead", pinned: true)], past: [day("behind", pinned: true)]), .upcoming)
        XCTAssertEqual(HomeFace.opening(upcoming: [day("ahead")], past: [day("behind")]), .upcoming)
        XCTAssertEqual(HomeFace.opening(upcoming: [], past: [day("behind")]), .past, "Only 已过 has days")
        XCTAssertEqual(HomeFace.opening(upcoming: [], past: []), .upcoming)
    }

    func testARatingIsAskedForOncePerVersionAfterAWeekWithAFewDays() throws {
        let suite = "HomeOpeningTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let weekLater = start.addingTimeInterval(ReviewPrompt.minimumUse)

        ReviewPrompt.noteUse(defaults: defaults, now: start)
        XCTAssertFalse(ReviewPrompt.takeTurn(dayCount: 9, defaults: defaults, now: start.addingTimeInterval(3600), version: "1.0"),
                       "Not in the first week")
        XCTAssertFalse(ReviewPrompt.takeTurn(dayCount: 4, defaults: defaults, now: weekLater, version: "1.0"),
                       "Not with only a few days")
        XCTAssertTrue(ReviewPrompt.takeTurn(dayCount: 5, defaults: defaults, now: weekLater, version: "1.0"))
        XCTAssertFalse(ReviewPrompt.takeTurn(dayCount: 6, defaults: defaults, now: weekLater, version: "1.0"),
                       "Once per version")
        XCTAssertTrue(ReviewPrompt.takeTurn(dayCount: 6, defaults: defaults, now: weekLater, version: "1.1"))
    }
}

final class AppEntryPointTests: XCTestCase {
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        CNDate.calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func testMonthlyFeedUsesOccurrenceMonthAndKeepsPinsOnTheirDate() throws {
        let today = date(2026, 4, 23)
        let moon = try XCTUnwrap(SampleData.days.first { $0.id == "midautumn" })
        let next = Day(id: "next", title: "next", date: date(2027, 9, 1), category: .life, photo: .home, pinned: true)
        let early = Day(id: "early", title: "early", date: date(2026, 9, 2), category: .life, photo: .home)
        let months = HomeMonth.sections([next, moon, early], today: today)
        XCTAssertEqual(months.map(\.id), [date(2026, 9, 1), date(2027, 9, 1)])
        XCTAssertEqual(months.map { $0.days.map(\.id) }, [["early", "midautumn"], ["next"]])
    }

    func testMonthlyPastFeedStartsWithMostRecentDay() {
        let older = Day(id: "old", title: "old", date: date(2025, 12, 26), category: .life, photo: .home, pinned: true)
        let recent = Day(id: "recent", title: "recent", date: date(2026, 1, 1), category: .life, photo: .home)
        let months = HomeMonth.sections([older, recent], today: date(2026, 1, 2))
        XCTAssertEqual(months.map(\.id), [date(2026, 1, 1), date(2025, 12, 1)])
    }

    func testNewDayAndDayLinksRoute() {
        XCTAssertEqual(DeepLink(PendingLink.newDay), .newDay)
        XCTAssertEqual(DeepLink(DeepLink.url(forDayID: "wedding")), .day("wedding"))
    }

    func testDayLinksPreserveAnEntireImportedIdentifier() {
        for id in ["trip/2026", "/", "/Seattle trip/", "旅行?计划#1", "literal%2F"] {
            XCTAssertEqual(DeepLink(DeepLink.url(forDayID: id)), .day(id))
        }
        XCTAssertEqual(DeepLink(URL(string: "daysremember://day/trip/2026")!), .day("trip/2026"))
    }

    func testLeadingCombiningMarkDoesNotRouteToAnotherDay() {
        let plain = "trip"
        let marked = "\u{0301}" + plain
        let routes = [plain, marked].map { DeepLink(DeepLink.url(forDayID: $0)) }
        XCTAssertEqual(routes, [.day(plain), .day(marked)])
        XCTAssertEqual(DeepLink(URL(string: "daysremember://day/%CC%81trip")!), .day(marked))
    }

    func testAPendingLinkIsTakenOnce() throws {
        let suite = "AppEntryPointTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertNil(PendingLink.take(defaults: defaults))
        PendingLink.request(PendingLink.newDay, defaults: defaults)
        XCTAssertEqual(PendingLink.take(defaults: defaults), PendingLink.newDay)
        XCTAssertNil(PendingLink.take(defaults: defaults))
    }

    func testListWidgetShowsPinnedThenNearestThenRecent() {
        let today = date(2026, 10, 2)
        let soon = Day(id: "soon", title: "soon", date: date(2026, 10, 5), category: .life, photo: .home)
        let later = Day(id: "later", title: "later", date: date(2026, 12, 1), category: .life, photo: .home)
        let past = Day(id: "past", title: "past", date: date(2026, 9, 1), category: .life, photo: .home)
        var pinned = Day(id: "pinned", title: "pinned", date: date(2027, 3, 1), category: .life, photo: .home)
        pinned.pinned = true
        XCTAssertEqual(WidgetDay.list(in: [past, later, soon, pinned], today: today, limit: 3).map(\.id),
                       ["pinned", "soon", "later"])
        XCTAssertEqual(WidgetDay.list(in: [past, soon], today: today, limit: 6).map(\.id), ["soon", "past"])
    }

    func testTheShortcutSaysHowManyDaysAreLeftOrHavePassed() {
        let day = Day(id: "trip", title: "北海道旅行", date: date(2026, 10, 5), category: .travel, photo: .japan)
        XCTAssertEqual(DaysUntilIntent.sentence(for: day, info: DayInfo.compute(day, today: date(2026, 10, 2))),
                       "「北海道旅行」还有 3 天")
        XCTAssertEqual(DaysUntilIntent.sentence(for: day, info: DayInfo.compute(day, today: date(2026, 10, 15))),
                       "「北海道旅行」已经过去 10 天")
        XCTAssertEqual(DaysUntilIntent.sentence(for: day, info: DayInfo.compute(day, today: date(2026, 10, 5))),
                       "今天是「北海道旅行」")
    }
}
