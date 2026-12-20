import XCTest
@testable import DaysRemember

/// Deleting permanently, or clearing internal copies, leaves no copy of the deleted data, or of
/// its photos, on the device.
@MainActor
final class LocalCopyDeletionTests: XCTestCase {
    private func withStore(_ body: (DayStore, UserDefaults, URL) throws -> Void) throws {
        let suite = "LocalCopyDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let photos = directory.appendingPathComponent("photos", isDirectory: true)
        try body(DayStore(defaults: defaults, photoDirectory: photos), defaults, photos)
    }

    private func day(_ title: String, photo: Data? = nil) -> Day {
        Day(id: "deletion-test.\(UUID().uuidString)", title: title, date: Date(timeIntervalSince1970: 1_700_000_000),
            category: .life, photo: .home, photoData: photo)
    }

    private func library(_ days: [Day]) -> DayBackup {
        DayBackup(days: days, categories: CategoryDefinition.system, deletedDays: [])
    }

    private func photoFiles(in directory: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    }

    func testPermanentDeletionRemovesTheDayFromEveryLocalCopy() throws {
        try withStore { store, defaults, photos in
            let kept = day("Kept")
            let deleted = day("Deleted", photo: Data((0..<64).map { _ in UInt8.random(in: 0...255) }))
            try store.restoreBackup(library([kept, deleted]))
            try store.keepMigrationBackup()
            // A synced edit leaves the version it replaced in 同步保留版本 and in the recovery copy.
            var remote = deleted
            remote.note = "Edited elsewhere"
            try store.applyCloudUpdate(CloudLibraryUpdate(upsertedDays: [remote], recoveryDays: [deleted]))
            store.delete(remote)
            XCTAssertEqual(store.deletedDays.map(\.id), [deleted.id])
            XCTAssertFalse(store.syncConflicts.isEmpty)
            XCTAssertEqual(photoFiles(in: photos).count, 1)

            store.permanentlyDeleteDay(id: deleted.id)

            XCTAssertTrue(store.deletedDays.isEmpty)
            XCTAssertTrue(store.syncConflicts.isEmpty)
            for key in ["days.v2", "deletedDays.v1", "syncConflicts.v1", "recoveryBackup.v1", "preCloudKitBackup.v1"] {
                let text = defaults.data(forKey: key).map { String(decoding: $0, as: UTF8.self) } ?? ""
                XCTAssertFalse(text.contains(deleted.id), key)
            }
            XCTAssertEqual(photoFiles(in: photos), [])
            XCTAssertEqual(store.days, [kept])

            let relaunched = DayStore(defaults: defaults, photoDirectory: photos)
            XCTAssertNil(relaunched.loadError)
            XCTAssertEqual(relaunched.days, [kept])
            XCTAssertTrue(relaunched.deletedDays.isEmpty)
            XCTAssertTrue(relaunched.syncConflicts.isEmpty)
        }
    }

    func testClearingInternalCopiesKeepsTheLibraryAndRemovesPhotosOnlyTheyUsed() throws {
        try withStore { store, defaults, photos in
            let replaced = day("Replaced", photo: Data([1, 2, 3, 4]))
            let current = day("Current", photo: Data([5, 6, 7, 8]))
            try store.restoreBackup(library([replaced]))
            try store.keepMigrationBackup()
            try store.restoreBackup(library([current]))
            defaults.set(Data("raw".utf8), forKey: "unreadableData.v1")
            XCTAssertTrue(store.hasInternalCopies)
            XCTAssertEqual(photoFiles(in: photos).count, 2)

            try store.clearInternalCopies()

            for key in ["recoveryBackup.v1", "preCloudKitBackup.v1", "unreadableData.v1"] {
                XCTAssertNil(defaults.object(forKey: key), key)
            }
            XCTAssertFalse(store.hasInternalCopies)
            XCTAssertEqual(store.days, [current])
            XCTAssertEqual(photoFiles(in: photos).count, 1)
            // The decision stands: turning sync on later doesn't keep a new pre-migration backup.
            try store.keepMigrationBackup()
            XCTAssertFalse(store.hasMigrationBackup)

            let relaunched = DayStore(defaults: defaults, photoDirectory: photos)
            XCTAssertNil(relaunched.loadError)
            XCTAssertEqual(relaunched.days, [current])
        }
    }

    func testPermanentDeletionCanBeRetriedWhenAnotherBackedUpPhotoIsUnreadable() throws {
        try withStore { store, defaults, photos in
            let target = day("Delete permanently")
            let other = day("Other", photo: Data([1, 2, 3]))
            try store.restoreBackup(library([target, other]))
            try store.keepMigrationBackup()
            try store.restoreBackup(library([target]))
            let otherFile = try XCTUnwrap(photoFiles(in: photos).first)
            let url = photos.appending(path: otherFile)
            try Data([99]).write(to: url, options: .atomic)
            store.delete(target)
            let keys = ["deletedDays.v1", "recoveryBackup.v1", "preCloudKitBackup.v1"]
            let before = keys.map { defaults.data(forKey: $0) }

            XCTAssertFalse(store.permanentlyDeleteDay(id: target.id))
            XCTAssertNotNil(store.saveError)
            XCTAssertEqual(store.deletedDays.map(\.id), [target.id])
            XCTAssertEqual(keys.map { defaults.data(forKey: $0) }, before)

            try XCTUnwrap(other.photoData).write(to: url, options: .atomic)
            XCTAssertTrue(store.permanentlyDeleteDay(id: target.id))
            XCTAssertNil(store.saveError)
            XCTAssertTrue(store.deletedDays.isEmpty)
            XCTAssertEqual(try DayBackup.decode(store.exportMigrationBackup()).days, [other])
            try store.restorePreviousBackup()
            XCTAssertEqual(store.days, [other])
        }
    }

    func testOldConfirmationDoesNotEraseALaterDeletionOfTheSameDay() throws {
        try withStore { store, defaults, photos in
            var target = day("Original")
            store.add(target)
            store.delete(target)
            let selection = try XCTUnwrap(store.deletedDays.first)
            target.title = "Revised"
            try store.applyCloudUpdate(CloudLibraryUpdate(upsertedDays: [target]))
            try store.applyCloudUpdate(CloudLibraryUpdate(deletedDayIDs: [target.id]))

            XCTAssertTrue(store.permanentlyDeleteDay(id: selection.id, confirming: selection))
            let reloaded = DayStore(defaults: defaults, photoDirectory: photos)
            XCTAssertEqual(reloaded.deletedDays.map(\.day), [target])
            XCTAssertFalse(reloaded.syncConflicts.isEmpty)
        }
    }

    func testConfirmationStillScrubsOtherCopiesAfterTheTrashEntryExpires() throws {
        try withStore { store, defaults, photos in
            let target = day("Selected", photo: Data([1, 2, 3]))
            let kept = day("Unrelated", photo: Data([4, 5, 6]))
            try store.restoreBackup(library([target, kept]))
            try store.keepMigrationBackup()
            let deletedAt = Date.now.addingTimeInterval(60 - DayStore.retention)
            let targetVersion = SyncConflict(record: .day(target))
            let keptVersion = SyncConflict(record: .day(kept))
            try store.restoreBackup(DayBackup(days: [kept], categories: store.categories,
                                              deletedDays: [DeletedDay(day: target, deletedAt: deletedAt)],
                                              syncConflicts: [targetVersion, keptVersion]))
            let selection = try XCTUnwrap(store.deletedDays.first)
            store.expireRetainedCopies(now: deletedAt.addingTimeInterval(DayStore.retention + 1))
            XCTAssertTrue(store.deletedDays.isEmpty)
            XCTAssertEqual(store.syncConflicts, [targetVersion, keptVersion])

            let recovery = try XCTUnwrap(defaults.data(forKey: "recoveryBackup.v1"))
            defaults.set(Data("unreadable".utf8), forKey: "recoveryBackup.v1")
            XCTAssertFalse(store.permanentlyDeleteDay(id: selection.id))
            XCTAssertEqual(store.syncConflicts, [targetVersion, keptVersion])
            defaults.set(recovery, forKey: "recoveryBackup.v1")
            XCTAssertTrue(store.permanentlyDeleteDay(id: selection.id))
            XCTAssertEqual(store.days, [kept])
            XCTAssertEqual(store.syncConflicts, [keptVersion])
            XCTAssertEqual(try DayBackup.decode(store.exportMigrationBackup()).days, [kept])
            XCTAssertEqual(photoFiles(in: photos).count, 1)
            try store.restorePreviousBackup()
            XCTAssertEqual(store.days, [kept])
        }
    }

    func testStaleConfirmationPreservesAnAlreadyRestoredDayAndItsBackup() throws {
        try withStore { store, _, _ in
            let restored = day("Restored", photo: Data([1, 2, 3]))
            try store.restoreBackup(library([restored]))
            try store.keepMigrationBackup()
            store.delete(restored)
            let selection = try XCTUnwrap(store.deletedDays.first)
            store.restoreDeletedDay(id: selection.id)
            XCTAssertTrue(store.permanentlyDeleteDay(id: selection.id))
            XCTAssertEqual(store.days, [restored])
            XCTAssertEqual(try DayBackup.decode(store.exportMigrationBackup()).days, [restored])
        }
    }

    func testClearingInternalCopiesDeletesQuarantinedPhotosAfterRepair() throws {
        try withStore { store, defaults, photos in
            let covered = day("Photo", photo: Data([1, 2, 3]))
            XCTAssertTrue(store.add(covered))
            let backup = try DayBackup.decode(store.exportBackup())
            let url = photos.appending(path: try XCTUnwrap(photoFiles(in: photos).first))
            let damaged = Data([1, 9, 3])
            try damaged.write(to: url, options: .atomic)
            let repaired = DayStore(defaults: defaults, photoDirectory: photos)
            XCTAssertNotNil(repaired.loadError)
            try repaired.restoreBackup(backup)
            let files = PhotoFileStore(directory: photos)
            XCTAssertTrue(files.hasUnreadablePhotos)
            // Older versions could clear the defaults key but leave the quarantine directory behind.
            defaults.removeObject(forKey: "unreadableData.v1")
            XCTAssertTrue(repaired.hasInternalCopies)

            try repaired.clearInternalCopies()

            XCTAssertFalse(files.hasUnreadablePhotos)
            XCTAssertFalse(repaired.hasInternalCopies)
            XCTAssertFalse(try files.originalFiles().values.contains(damaged))
            XCTAssertEqual(DayStore(defaults: defaults, photoDirectory: photos).days, [covered])
        }
    }
}
