import XCTest
@testable import DaysRemember

final class MissingDaysHoldTests: XCTestCase {
    private func day(_ id: String) -> Day {
        Day(id: id, title: id, date: Date(timeIntervalSince1970: 1_700_000_000), category: .life, photo: .home)
    }

    private func name(_ day: Day) -> String { CloudLibraryRecord.day(day).recordName }

    func testNothingMissingHoldsNothing() {
        XCTAssertNil(MissingDaysHold(missing: []))
    }

    func testTheNoticeCountsOnlyDays() throws {
        let category = CategoryDefinition(id: "custom.c", name: "C", icon: "tag", colorToken: .sage, isSystem: false)
        let hold = try XCTUnwrap(MissingDaysHold(
            missing: [name(day("a")), name(day("b")), CloudLibraryRecord.category(category).recordName]))
        XCTAssertEqual(hold.dayCount, 2)
    }

    func testADayBackInTheLibraryLeavesTheHold() throws {
        let a = day("a"), b = day("b")
        let hold = try XCTUnwrap(MissingDaysHold(missing: [name(a), name(b)]))
        let next = try XCTUnwrap(hold.updating(days: [a, day("new")], categories: []) { _ in true })
        XCTAssertEqual(next.records, [name(b)])
    }

    func testADayICloudNoLongerHoldsLeavesTheHold() throws {
        let a = day("a"), b = day("b")
        let hold = try XCTUnwrap(MissingDaysHold(missing: [name(a), name(b)]))
        let next = try XCTUnwrap(hold.updating(days: [], categories: []) { $0 != self.name(a) })
        XCTAssertEqual(next.records, [name(b)])
    }

    func testTheHoldEndsOnceNothingIsLeft() throws {
        let a = day("a")
        let hold = try XCTUnwrap(MissingDaysHold(missing: [name(a)]))
        XCTAssertNil(hold.updating(days: [a], categories: []) { _ in true },
                     "A resolved hold no longer needs confirmation")
    }
}
