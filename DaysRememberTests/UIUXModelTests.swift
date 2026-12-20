import UserNotifications
import XCTest
@testable import DaysRemember

final class UIUXModelTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    /// The delegate must be in place before launch finishes, or the tap on a reminder that launched
    /// the app can arrive with nobody to route it, and the app opens on Home.
    @MainActor
    func testAppInstallsTheNotificationDelegateAsItIsCreated() {
        let center = UNUserNotificationCenter.current()
        let installed = center.delegate
        defer { center.delegate = installed }
        center.delegate = nil
        _ = DaysRememberApp()
        XCTAssertTrue(center.delegate is NotificationDelegate)
    }

    /// The app changes language without relaunching, so the icon names must not be resolved once.
    @MainActor
    func testCategoryIconNamesFollowTheAppLanguage() {
        let defaults = SharedStorage.defaults
        let previous = defaults.object(forKey: AppLocalization.languageKey)
        defer { defaults.set(previous, forKey: AppLocalization.languageKey) }
        defaults.set("zh-Hans", forKey: AppLocalization.languageKey)
        XCTAssertEqual(CategoryEditorView.iconChoices(for: "heart").first?.label, "爱心")
        defaults.set("en", forKey: AppLocalization.languageKey)
        XCTAssertEqual(CategoryEditorView.iconChoices(for: "heart").first?.label, "Heart")
    }

    /// A category stored with an older sticker name shows its icon selected, even one the grid
    /// doesn't otherwise offer.
    @MainActor
    func testLegacyCategoryIconIsSelectedInTheEditor() {
        for legacy in ["plane", "cake", "cap", "paw", "sun", "ring"] {
            let choices = CategoryEditorView.iconChoices(for: legacy)
            XCTAssertEqual(choices.filter { CategoryEditorView.isSelected($0.symbol, icon: legacy) }.count, 1, legacy)
        }
        XCTAssertEqual(CategoryEditorView.iconChoices(for: "heart").count, CategoryEditorView.iconChoices(for: "tag").count)
    }

    func testLegacyCategoryIconsKeepTheirMeaning() {
        let icons = ["plane": "airplane", "cake": "birthday.cake",
                     "cap": "graduationcap", "paw": "pawprint",
                     "sun": "sun.max", "ring": "circle.circle",
                     "heart": "heart", "person.2": "person.2"]
        for (stored, symbol) in icons {
            XCTAssertEqual(CategoryDefinition.symbolName(for: stored), symbol)
        }
    }

    func testSystemCategoriesSuggestDistinctPickerCovers() {
        let covers = DayCategory.allCases.compactMap { PhotoStyle.defaultCover(forCategoryID: $0.rawValue) }
        XCTAssertEqual(covers.count, DayCategory.allCases.count)
        XCTAssertEqual(Set(covers.map(\.assetName)).count, covers.count)
        XCTAssertTrue(covers.allSatisfy(PhotoStyle.pickerOptions.contains))
        XCTAssertEqual(PhotoStyle.defaultCover(forCategoryID: "travel")?.assetName, "FlatCoast")
        XCTAssertNil(PhotoStyle.defaultCover(forCategoryID: "custom.trip"))
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        suite = "UIUXModelTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults?.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    func testOldDayJSONDefaultsCategoryIDAndCoverFocus() throws {
        let json = """
        [{
            "id": "old",
            "title": "旧日子",
            "date": 0,
            "recurring": true,
            "lunar": false,
            "category": "travel",
            "categoryLabel": "旅行",
            "photo": "home",
            "note": "",
            "location": "",
            "pinned": false
        }]
        """
        let days = try JSONDecoder().decode([Day].self, from: Data(json.utf8))

        XCTAssertEqual(days.first?.categoryID, DayCategory.travel.rawValue)
        XCTAssertEqual(days.first?.coverFocusX, 0.5)
        XCTAssertEqual(days.first?.coverFocusY, 0.5)
    }

    @MainActor
    func testDeletingCustomCategoryMigratesDays() {
        let store = DayStore(defaults: defaults)
        store.days = []
        let custom = store.addCategory(name: "朋友", icon: "person.2", colorToken: .dusty)
        store.add(Day(id: "friend", title: "朋友聚会", date: Date(),
                      category: .life, photo: .home,
                      categoryID: custom.id, categoryLabel: custom.name))

        store.deleteCategory(id: custom.id, migrateTo: DayCategory.work.rawValue)

        XCTAssertFalse(store.categories.contains(where: { $0.id == custom.id }))
        XCTAssertEqual(store.days.first?.categoryID, DayCategory.work.rawValue)
        XCTAssertEqual(store.days.first?.categoryLabel, DayCategory.work.label)
    }

    @MainActor
    func testSortedDaysOrdersByPinnedThenUpcomingThenDistance() {
        let store = DayStore(defaults: defaults)
        let today = CNDate.calendar.startOfDay(for: Today.date)
        func offset(_ days: Int) -> Date {
            CNDate.calendar.date(byAdding: .day, value: days, to: today)!
        }
        // Pinned but past — outranks every unpinned day regardless of distance.
        let pinnedPast = Day(id: "pinned-past", title: "pinned past",
                             date: offset(-400), category: .life, photo: .home,
                             pinned: true)
        // Far-future, unpinned — should sort behind close-future.
        let farFuture = Day(id: "far", title: "far",
                            date: offset(400), category: .life, photo: .home)
        // Close-future, unpinned — runner-up after pinned.
        let nearFuture = Day(id: "near", title: "near",
                             date: offset(5), category: .life, photo: .home)
        // Past, unpinned — sorts last.
        let past = Day(id: "past", title: "past",
                       date: offset(-5), category: .life, photo: .home)

        store.days = [past, farFuture, nearFuture, pinnedPast]
        let sorted = store.sortedDays(store.days)

        XCTAssertEqual(sorted.map(\.id), ["pinned-past", "near", "far", "past"])
    }

    @MainActor
    func testSearchMatchesAllFourFieldsInFeedOrderAndFollowsCategoryEdits() {
        let store = DayStore(defaults: defaults)
        let today = date(2026, 4, 23)
        var group = store.addCategory(name: "Kyoto trips", icon: "map", colorToken: .sage)
        store.days = [
            Day(id: "old", title: "Past", date: date(2025, 4, 1), category: .life, photo: .home, note: "Kyoto"),
            Day(id: "place", title: "Next", date: today, category: .travel, photo: .home, location: "KYOTO"),
            Day(id: "title", title: "Kyoto", date: date(2026, 5, 1), category: .life, photo: .home),
            Day(id: "group", title: "Trip", date: today, category: .life, photo: .home, categoryID: group.id, pinned: true),
            Day(id: "other", title: "Tokyo", date: today, category: .life, photo: .home)
        ]
        XCTAssertEqual(store.days(matching: "kyoto", today: today).map(\.id), ["group", "place", "title", "old"])
        group.name = "Tokyo trips"
        XCTAssertTrue(store.updateCategory(group))
        XCTAssertEqual(store.days(matching: "kyoto", today: today).map(\.id), ["place", "title", "old"])
    }

    func testNotificationTriggerUsesConfiguredTime() {
        let cal = CNDate.calendar
        let display = date(2026, 7, 20)
        let now = date(2026, 7, 1)

        let trigger = NotificationManager.triggerDate(displayDate: display, offset: 7,
                                                      hour: 16, minute: 30, now: now,
                                                      calendar: cal)

        XCTAssertEqual(cal.component(.day, from: trigger!), 13)
        XCTAssertEqual(cal.component(.hour, from: trigger!), 16)
        XCTAssertEqual(cal.component(.minute, from: trigger!), 30)
    }

    @MainActor
    func testEmptyReminderOverrideDoesNotFallBackToGlobalSettings() {
        let keys = ["notif.pre7", "notif.pre3", "notif.pre1", "notif.day0"]
        let defaults = UserDefaults.standard
        let saved = keys.map { defaults.object(forKey: $0) }
        let timestampKey = "icloud.localTimestamp.icloud.settings.v1"
        let timestamp = SharedStorage.defaults.object(forKey: timestampKey)
        defer {
            for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) }
            SharedStorage.defaults.set(timestamp, forKey: timestampKey)
        }
        let settings = AppSettings()
        settings.notifPre7 = true
        settings.notifPre3 = true
        settings.notifPre1 = false
        settings.notifDay0 = true
        var day = Day(id: "reminders", title: "Reminder", date: Date(), category: .life, photo: .home)
        let manager = NotificationManager.shared
        XCTAssertEqual(manager.offsets(for: day, settings: settings), [7, 3, 0])
        day.reminderOffsets = []
        XCTAssertEqual(manager.offsets(for: day, settings: settings), [])
        day.reminderOffsets = [-1]
        XCTAssertEqual(manager.offsets(for: day, settings: settings), [])
        day.reminderOffsets = [3, 0, 3, -1]
        XCTAssertEqual(manager.offsets(for: day, settings: settings), [3, 0])
    }

    func testReminderTimeKeepsTheChosenHourAndClamps() {
        for hour in [0, 7, 8, 21, 22, 23] {
            let time = NotificationManager.notificationTime(hour: hour, minute: 15)
            XCTAssertEqual(time.hour, hour)
            XCTAssertEqual(time.minute, 15)
        }
        let late = NotificationManager.notificationTime(hour: 99, minute: 99)
        XCTAssertEqual(late.hour, 23)
        XCTAssertEqual(late.minute, 59)
        let early = NotificationManager.notificationTime(hour: -1, minute: -1)
        XCTAssertEqual(early.hour, 0)
        XCTAssertEqual(early.minute, 0)
    }

    func testLateNightTriggerStaysOnTheChosenDay() {
        let cal = CNDate.calendar
        let display = date(2026, 7, 20)
        let now = date(2026, 7, 1)

        let trigger = NotificationManager.triggerDate(displayDate: display, offset: 1,
                                                      hour: 23, minute: 15, now: now,
                                                      calendar: cal)

        XCTAssertEqual(cal.component(.day, from: trigger!), 19)
        XCTAssertEqual(cal.component(.hour, from: trigger!), 23)
        XCTAssertEqual(cal.component(.minute, from: trigger!), 15)
    }

    func testAppSettingsSnapshotCodableRoundTrip() throws {
        let json = """
        {
            "hasOnboarded": true,
            "notifPre7": false,
            "notifPre3": true,
            "notifPre1": true,
            "notifDay0": false,
            "memoryEnabled": true,
            "momentsEnabled": false,
            "notificationHour": 21,
            "notificationMinute": 45,
            "greetingHour": 7,
            "greetingMinute": 30
        }
        """

        let snapshot = try JSONDecoder().decode(AppSettingsSnapshot.self, from: Data(json.utf8))
        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(AppSettingsSnapshot.self, from: encoded)

        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.notificationHour, 21)
        XCTAssertEqual(decoded.notificationMinute, 45)
        XCTAssertEqual(decoded.greetingHour, 7)
        XCTAssertEqual(decoded.greetingMinute, 30)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return CNDate.calendar.date(from: components)!
    }
}
