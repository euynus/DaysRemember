import CloudKit
import XCTest
@testable import DaysRemember

@MainActor
final class CloudLibrarySyncTests: XCTestCase {
    private func day(_ id: String = "day", title: String = "Local", photo: Data? = nil) -> Day {
        Day(id: id, title: title, date: Date(timeIntervalSince1970: 1_700_000_000),
            category: .life, photo: .home, photoData: photo)
    }

    private func withDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory)
    }

    private func record(_ day: Day, directory: URL, revision: String = UUID().uuidString) throws -> CKRecord {
        try CloudLibraryRecord.day(day).makeRecord(systemFields: nil, revision: revision, assetDirectory: directory)
    }

    /// A record as a newer version might write it, with a cover this version doesn't know.
    private func recordWithUnknownCover(_ day: Day, directory: URL) throws -> CKRecord {
        let record = try record(day, directory: directory)
        let payload = try XCTUnwrap(record["payload"] as? Data)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        fields["photo"] = "aurora"
        record["payload"] = try JSONSerialization.data(withJSONObject: fields) as NSData
        XCTAssertThrowsError(try CloudLibraryRecord.decode(record))
        return record
    }

    private func futureSchemaRecord(_ day: Day, directory: URL) throws -> CKRecord {
        let record = try record(day, directory: directory)
        record["schemaVersion"] = 2 as NSNumber
        return record
    }

    func testPhotoLargerThanKVSUsesAssetAndRoundTripsAllDayFields() throws {
        try withDirectory { directory in
            var original = day(photo: Data(repeating: 0xA5, count: 2_000_000))
            original.note = "Private note"
            original.location = "Home"
            original.recurring = true
            original.lunar = true
            original.pinned = true
            original.reminderOffsets = []
            original.coverFocusX = 0.25
            original.categoryID = "custom.remote"
            original.categoryLabel = "Remote category"
            let encoded = try record(original, directory: directory)
            let metadata = try XCTUnwrap(encoded["payload"] as? Data)
            XCTAssertLessThan(metadata.count, 10_000)
            XCTAssertNil(try JSONDecoder().decode(Day.self, from: metadata).photoData)
            XCTAssertNotNil(encoded["photo"] as? CKAsset)
            XCTAssertEqual(try CloudLibraryRecord.decode(encoded), .day(original))

            let fields = CloudLibraryRecord.systemFields(of: encoded)
            let restored = try CloudLibraryRecord.restoreSystemFields(fields)
            XCTAssertEqual(restored.recordID, encoded.recordID)
            XCTAssertEqual(restored.recordType, encoded.recordType)
            XCTAssertNil(restored["payload"])
        }
    }

    /// The checkpoint is the only record of the photos beside it; one it no longer uses is deleted.
    func testCheckpointDeletesPhotosItNoLongerUses() throws {
        try withDirectory { directory in
            let url = directory.appendingPathComponent("state.json")
            let photos = directory.appendingPathComponent("Photos")
            var state = CloudLibraryState()
            try state.updateLocal(days: [day(photo: Data([1, 2, 3]))], categories: [], inferDeletions: false)
            try state.write(to: url)
            try state.updateLocal(days: [day(photo: Data([4, 5, 6]))], categories: [], inferDeletions: false)
            try state.write(to: url)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: photos.path).count, 1)
            XCTAssertEqual(try CloudLibraryState.read(from: url).records.values.first?.value, .day(day(photo: Data([4, 5, 6]))))

            try state.updateLocal(days: [], categories: [], inferDeletions: true)
            try state.write(to: url)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: photos.path), [])
        }
    }

    func testMissingPhotoInvalidIdentityAndFutureSchemaAreRejected() throws {
        try withDirectory { directory in
            let encoded = try record(day(photo: Data([1, 2, 3])), directory: directory)
            encoded["photo"] = nil
            XCTAssertThrowsError(try CloudLibraryRecord.decode(encoded))
            encoded["schemaVersion"] = 2 as NSNumber
            XCTAssertThrowsError(try CloudLibraryRecord.decode(encoded))

            let mismatched = try record(day("first"), directory: directory)
            mismatched["payload"] = try JSONEncoder().encode(day("other")) as NSData
            XCTAssertThrowsError(try CloudLibraryRecord.decode(mismatched))
            let poisoned = try record(day(), directory: directory)
            poisoned["payload"] = try JSONEncoder().encode(day(title: " ")) as NSData
            XCTAssertThrowsError(try CloudLibraryRecord.decode(poisoned))
        }
    }

    func testBootstrapServerWinsSameIDAndPreservesLocalRecoveryPhoto() throws {
        try withDirectory { directory in
            let local = day(photo: Data([7, 8, 9]))
            let remote = day(title: "Server", photo: Data([4, 5, 6]))
            let unrelated = day("local-only")
            var state = CloudLibraryState()
            try state.updateLocal(days: [local, unrelated], categories: [], inferDeletions: false)
            try state.receive(record(remote, directory: directory))
            XCTAssertEqual(state.records[CloudLibraryRecord.day(local).recordName]?.value, .day(remote))
            XCTAssertEqual(state.pendingRemoteUpdate.recoveryDays, [local])
            XCTAssertEqual(state.pendingRemoteUpdate.upsertedDays, [remote])
            XCTAssertEqual(state.records[CloudLibraryRecord.day(unrelated).recordName]?.value, .day(unrelated))
            XCTAssertTrue(state.records[CloudLibraryRecord.day(unrelated).recordName]?.dirty == true)
        }
    }

    func testUnchangedServerVersionPreservesDirtyOfflineEditAcrossRestart() throws {
        try withDirectory { directory in
            let original = day()
            let edited = day(title: "Offline edit", photo: Data([3, 2, 1]))
            let server = try record(original, directory: directory)
            let name = CloudLibraryRecord.day(original).recordName
            var state = CloudLibraryState()
            try state.receive(server)
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            try state.updateLocal(days: [edited], categories: [], inferDeletions: true)
            let stateURL = directory.appendingPathComponent("state.json")
            try state.write(to: stateURL)
            state = try CloudLibraryState.read(from: stateURL)
            try state.receive(server)
            XCTAssertEqual(state.records[name]?.value, .day(edited))
            XCTAssertTrue(state.records[name]?.dirty == true)
            XCTAssertTrue(state.pendingRemoteUpdate.isEmpty)
            XCTAssertNotNil(state.records[name]?.systemFields)

            // Both changed the title, and the server's wins; the photo only this device changed survives.
            let changed = day(title: "Concurrent server edit")
            try state.receive(record(changed, directory: directory))
            var merged = changed
            merged.photoData = edited.photoData
            XCTAssertEqual(state.pendingRemoteUpdate.recoveryDays, [edited])
            XCTAssertEqual(state.pendingRemoteUpdate.upsertedDays, [merged])
            XCTAssertEqual(state.records[name]?.value, .day(merged))
            XCTAssertTrue(state.records[name]?.dirty == true)
        }
    }

    func testAcknowledgingOldUploadDoesNotDiscardNewerLocalEdit() throws {
        try withDirectory { directory in
            let first = day()
            let newer = day(title: "Edited during upload")
            let value = CloudLibraryRecord.day(first)
            var state = CloudLibraryState()
            try state.updateLocal(days: [first], categories: [], inferDeletions: false)
            let revision = try XCTUnwrap(state.records[value.recordName]?.revision)
            state.records[value.recordName]?.sentRevision = revision
            state.records[value.recordName]?.sentFingerprint = try value.fingerprint()
            let sent = try record(first, directory: directory, revision: revision)
            try state.updateLocal(days: [newer], categories: [], inferDeletions: true)
            try state.acknowledgeSave(sent)
            XCTAssertEqual(state.records[value.recordName]?.value, .day(newer))
            XCTAssertTrue(state.records[value.recordName]?.dirty == true)
            try state.receive(sent)
            XCTAssertEqual(state.records[value.recordName]?.value, .day(newer))
            XCTAssertTrue(state.pendingRemoteUpdate.isEmpty)
        }
    }

    func testPendingEventsCoalesceByIDAndRemoteDeleteKeepsUnrelatedLocalRecord() throws {
        try withDirectory { directory in
            let first = day()
            let other = day("unrelated")
            var state = CloudLibraryState()
            try state.updateLocal(days: [first, other], categories: [], inferDeletions: false)
            try state.receive(record(day(title: "Server changed"), directory: directory))
            state.receiveDeletion(CloudLibraryRecord.day(first).recordID)
            XCTAssertTrue(state.pendingRemoteUpdate.upsertedDays.isEmpty)
            XCTAssertEqual(state.pendingRemoteUpdate.deletedDayIDs, [first.id])
            XCTAssertEqual(state.records[CloudLibraryRecord.day(other).recordName]?.value, .day(other))
            try state.receive(record(first, directory: directory))
            XCTAssertTrue(state.pendingRemoteUpdate.deletedDayIDs.isEmpty)
            XCTAssertEqual(state.pendingRemoteUpdate.upsertedDays, [first])

            let category = CategoryDefinition(id: "custom", name: "Custom", icon: "tag", colorToken: .sage, isSystem: false)
            state.pendingRemoteUpdate.upsert(.category(category))
            state.pendingRemoteUpdate.delete(id: category.id, recordType: "LibraryCategory")
            XCTAssertTrue(state.pendingRemoteUpdate.upsertedCategories.isEmpty)
            state.pendingRemoteUpdate.upsert(.category(category))
            XCTAssertTrue(state.pendingRemoteUpdate.deletedCategoryIDs.isEmpty)
        }
    }

    func testLocalSnapshotOnlyQueuesActualChangesAndKnownDeletions() throws {
        try withDirectory { directory in
            let first = day()
            var state = CloudLibraryState()
            try state.receive(record(first, directory: directory))
            state.acknowledgeRemoteUpdate()
            let name = CloudLibraryRecord.day(first).recordName
            let revision = state.records[name]?.revision
            try state.updateLocal(days: [first], categories: [], inferDeletions: true)
            XCTAssertFalse(state.hasPendingChanges)
            XCTAssertEqual(state.records[name]?.revision, revision)
            try state.updateLocal(days: [], categories: [], inferDeletions: false)
            XCTAssertFalse(state.hasPendingChanges, "An initial empty snapshot is not a mass deletion")
            try state.updateLocal(days: [], categories: [], inferDeletions: true)
            XCTAssertTrue(state.records[name]?.dirty == true)
            XCTAssertNil(state.records[name]?.value)

            var unsent = CloudLibraryState()
            try unsent.updateLocal(days: [first], categories: [], inferDeletions: false)
            try unsent.updateLocal(days: [], categories: [], inferDeletions: true)
            XCTAssertFalse(unsent.hasPendingChanges)
        }
    }

    func testAccountChangeIsStickyAcrossRestartAndRequiresConfirmation() throws {
        try withDirectory { directory in
            var state = CloudLibraryState()
            XCTAssertTrue(state.acceptAccount("previous-account"))
            try state.receive(record(day(), directory: directory))
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            XCTAssertFalse(state.acceptAccount("new-account"))
            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)
            state = try CloudLibraryState.read(from: url)
            XCTAssertFalse(state.acceptAccount("previous-account"), "Sign-out/switch must not silently resume")
            XCTAssertTrue(state.acceptAccount("new-account", confirmed: true))
            XCTAssertFalse(state.hasFetched)
            XCTAssertTrue(state.hasPendingChanges)
            XCTAssertNil(state.records.values.first?.systemFields)
            XCTAssertNil(state.lastSentAt)
        }
    }

    /// Signing out and back into the same account keeps edits and deletions made in between:
    /// the server copies fetched again must not replace them.
    func testReconfirmingTheSameAccountKeepsOfflineChanges() throws {
        try withDirectory { directory in
            let kept = day("kept")
            let removed = day("removed")
            var state = CloudLibraryState()
            XCTAssertTrue(state.acceptAccount("account"))
            try state.receive(record(kept, directory: directory))
            try state.receive(record(removed, directory: directory))
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            var edited = kept
            edited.title = "Edited offline"
            try state.updateLocal(days: [edited], categories: [], inferDeletions: true)
            state.accountChangePending = true

            XCTAssertTrue(state.acceptAccount("account", confirmed: true))
            try state.receive(record(kept, directory: directory))
            try state.receive(record(removed, directory: directory))
            XCTAssertTrue(state.pendingRemoteUpdate.isEmpty)
            XCTAssertEqual(state.records[CloudLibraryRecord.day(edited).recordName]?.value, .day(edited))
            let deletion = state.records[CloudLibraryRecord.day(removed).recordName]
            XCTAssertNil(deletion?.value)
            XCTAssertEqual(deletion?.dirty, true)
        }
    }

    /// A deleted zone pauses sync until the user asks to upload this device's library again.
    func testDeletedZoneCanBeUploadedAgain() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let local = day()
        var state = CloudLibraryState()
        XCTAssertTrue(state.acceptAccount("account"))
        try state.receive(record(local, directory: directory))
        state.acknowledgeRemoteUpdate()
        state.hasFetched = true
        state.zoneExists = true
        state.zoneWasDeleted = true
        let url = directory.appendingPathComponent("state.json")
        try state.write(to: url)

        let sync = CloudLibrarySync(stateURL: url)
        XCTAssertEqual(sync.status, .zoneDeleted)
        sync.start(days: [local], categories: []) { _ in }
        await sync.reuploadAfterZoneDeletion()
        let persisted = try CloudLibraryState.read(from: url)
        XCTAssertFalse(persisted.zoneWasDeleted)
        XCTAssertFalse(persisted.zoneExists)
        let entry = persisted.records[CloudLibraryRecord.day(local).recordName]
        XCTAssertEqual(entry?.dirty, true)
        XCTAssertNil(entry?.systemFields)
    }

    func testStoppingForgetsTheCheckpointAndTheCopiesItKept() throws {
        try withDirectory { directory in
            let url = directory.appendingPathComponent("state.json")
            let photos = directory.appendingPathComponent("Photos")
            let aside = directory.appendingPathComponent("state.unreadable.json")
            let local = day(photo: Data([7, 8, 9]))
            var state = CloudLibraryState()
            XCTAssertTrue(state.acceptAccount("account"))
            try state.updateLocal(days: [local], categories: [], inferDeletions: false)
            try state.write(to: url)
            try Data("set aside".utf8).write(to: aside)

            let sync = CloudLibrarySync(stateURL: url)
            XCTAssertTrue(sync.hasStaleCheckpoints)
            sync.start(days: [local], categories: []) { _ in }
            sync.stop()

            for item in [url, photos, aside] {
                XCTAssertFalse(FileManager.default.fileExists(atPath: item.path), item.lastPathComponent)
            }
            XCTAssertEqual(sync.status, .idle)
            XCTAssertFalse(sync.isFirstDownloadPending)
            XCTAssertFalse(sync.hasStaleCheckpoints)

            // Starting again begins from an empty checkpoint that uploads the library afresh.
            sync.start(days: [local], categories: []) { _ in }
            let restarted = try CloudLibraryState.read(from: url)
            XCTAssertNil(restarted.accountRecordName)
            XCTAssertEqual(restarted.records[CloudLibraryRecord.day(local).recordName]?.dirty, true)
            sync.stop()
        }
    }

    /// A new device's feed and its first day's editor wait for the first download. Local records
    /// waiting to go up, which every new library has (its categories), don't end the wait; a
    /// failure that stops sync, or the fetch itself, does.
    func testTheFirstDownloadIsPendingFromTheStartUntilTheFirstFetch() throws {
        try withDirectory { directory in
            let sync = CloudLibrarySync(stateURL: directory.appendingPathComponent("state.json"))
            XCTAssertFalse(sync.isFirstDownloadPending, "Nothing is pending before sync starts")
            // Each sync stops before its sync task runs, so nothing reaches CloudKit.
            sync.start(days: [], categories: CategoryDefinition.system) { _ in }
            XCTAssertEqual(sync.status, .pending, "The categories wait to go up")
            XCTAssertTrue(sync.isFirstDownloadPending)
            sync.fail(CocoaError(.fileWriteUnknown))
            XCTAssertFalse(sync.isFirstDownloadPending, "A failure that stops sync ends the wait")
            sync.stop()

            let fetched = CloudLibrarySync(stateURL: directory.appendingPathComponent("fetched.json"))
            fetched.start(days: [], categories: CategoryDefinition.system) { _ in }
            XCTAssertTrue(fetched.isFirstDownloadPending)
            fetched.zoneFetchFinished(error: nil)
            XCTAssertFalse(fetched.isFirstDownloadPending, "The first fetch ends the wait")
            fetched.stop()
        }
    }

    private func withLanguage(_ language: String, _ body: () throws -> Void) rethrows {
        let defaults = SharedStorage.defaults
        let previous = defaults.object(forKey: AppLocalization.languageKey)
        defaults.set(language, forKey: AppLocalization.languageKey)
        defer { defaults.set(previous, forKey: AppLocalization.languageKey) }
        try body()
    }

    /// The status, the CloudKit error and its code are joined with the language's punctuation.
    func testCloudKitErrorUsesTheLanguagesPunctuation() throws {
        try withDirectory { directory in
            let sync = CloudLibrarySync(stateURL: directory.appendingPathComponent("state.json"))
            try withLanguage("en") {
                sync.fail(CKError(.networkFailure))
                let message = try XCTUnwrap(sync.errorMessage)
                XCTAssertTrue(message.hasPrefix("Sync incomplete; local data preserved: "), message)
                XCTAssertTrue(message.hasSuffix(" (\(CKError.Code.networkFailure.rawValue))"), message)
            }
            try withLanguage("zh-Hans") {
                sync.fail(CKError(.networkFailure))
                let message = try XCTUnwrap(sync.errorMessage)
                XCTAssertTrue(message.hasPrefix("同步未完成，本机数据已保留："), message)
                XCTAssertTrue(message.hasSuffix("（\(CKError.Code.networkFailure.rawValue)）"), message)
            }
        }
    }

    /// An error is kept as a value, not as text, so a language change reaches its message too.
    func testErrorMessageFollowsTheAppLanguage() throws {
        try withDirectory { directory in
            let sync = CloudLibrarySync(stateURL: directory.appendingPathComponent("state.json"))
            withLanguage("zh-Hans") { sync.fail(CKError(.networkFailure)) }
            try withLanguage("en") {
                let message = try XCTUnwrap(sync.errorMessage)
                XCTAssertTrue(message.hasPrefix("Sync incomplete; local data preserved: "), message)
            }
        }
    }

    /// The engine retries CloudKit errors itself; a fetch that then succeeds clears the old error.
    /// Problems that need the user stay.
    func testSuccessfulFetchClearsAnEarlierCloudKitError() throws {
        try withDirectory { directory in
            let sync = CloudLibrarySync(stateURL: directory.appendingPathComponent("state.json"))
            sync.fail(CKError(.networkFailure))
            XCTAssertEqual(sync.status, .failed)
            sync.zoneFetchFinished(error: nil)
            XCTAssertNil(sync.errorMessage)
            XCTAssertNotEqual(sync.status, .failed)

            sync.fail(CloudLibraryRecord.RecordError.metadataTooLarge)
            sync.zoneFetchFinished(error: nil)
            XCTAssertNotNil(sync.errorMessage)
        }
    }

    func testUnavailableAccountCanResumeWithAnEngineAndPendingChanges() throws {
        try withDirectory { directory in
            let url = directory.appending(path: "state.json")
            var state = CloudLibraryState()
            state.accountRecordName = "original-account"
            try state.write(to: url)
            let sync = CloudLibrarySync(stateURL: url)
            defer { sync.stop() }
            var account: String?
            sync.onSettingsAccountChange = { account = $0 }
            sync.start(days: [], categories: []) { _ in }
            sync.zoneFetchFinished(error: nil)
            sync.updateLocal(days: [day("pending")], categories: [])
            XCTAssertEqual(account, "original-account")

            XCTAssertFalse(sync.acceptAccountStatus(.temporarilyUnavailable))
            XCTAssertNil(account)
            sync.zoneFetchFinished(error: nil) // A late completion must not authorize the old account.
            XCTAssertNil(account)
            XCTAssertEqual(sync.status, .accountUnavailable)
            XCTAssertTrue(sync.status.needsResume(hasEngine: true))
            sync.fail(CKError(.notAuthenticated))
            sync.zoneFetchFinished(error: nil)
            XCTAssertNil(account)
            XCTAssertEqual(sync.status, .accountUnavailable)
            XCTAssertTrue(try CloudLibraryState.read(from: url).hasPendingChanges)
            XCTAssertFalse(sync.acceptAccountStatus(.noAccount))
            XCTAssertEqual(sync.status, .accountChanged)
            XCTAssertFalse(sync.status.needsResume(hasEngine: true))
            XCTAssertFalse(CloudLibrarySync.Status.zoneDeleted.needsResume(hasEngine: false))
            XCTAssertFalse(CloudLibrarySync.Status.syncing.needsResume(hasEngine: true))
        }
    }

    /// A day with more text than a CloudKit record holds stays pending without holding back the rest.
    func testOversizedRecordDoesNotHoldBackOthers() throws {
        try withDirectory { directory in
            var big = day("big", title: "Long notes")
            big.note = String(repeating: "长", count: 310_000)
            let small = day("small")
            var state = CloudLibraryState()
            try state.updateLocal(days: [big, small], categories: [], inferDeletions: false)
            let changes = [big, small].map { CKSyncEngine.PendingRecordZoneChange.saveRecord(CloudLibraryRecord.day($0).recordID) }

            let batch = try state.prepareBatch(changes, assetDirectory: directory)
            XCTAssertEqual(batch.saves.map(\.recordID), [CloudLibraryRecord.day(small).recordID])
            XCTAssertEqual(batch.tooLarge, [.day(big)])
            let pending = try XCTUnwrap(state.records[CloudLibraryRecord.day(big).recordName])
            XCTAssertTrue(pending.dirty)
            XCTAssertNil(pending.sentRevision)

            let sync = CloudLibrarySync(stateURL: directory.appendingPathComponent("state.json"))
            // Started, so it holds the record; it stops before its sync task runs.
            sync.start(days: [big, small], categories: []) { _ in }
            sync.reportTooLarge(batch.tooLarge)
            let message = try XCTUnwrap(sync.oversizedMessage)
            XCTAssertTrue(message.contains("Long notes"), message)
            XCTAssertNil(sync.errorMessage, "A notice doesn't stop sync")

            // A failure that comes meanwhile shows beside the notice and leaves it.
            sync.fail(CocoaError(.fileWriteUnknown))
            XCTAssertNotNil(sync.errorMessage)
            XCTAssertEqual(sync.oversizedMessage, message)
            sync.reportTooLarge([])
            XCTAssertEqual(sync.oversizedMessage, message, "The record is still too large")

            // Once its note fits, the next batch clears the notice.
            var shortened = big
            shortened.note = "Short"
            sync.updateLocal(days: [shortened, small], categories: [])
            sync.reportTooLarge([])
            XCTAssertNil(sync.oversizedMessage)
            sync.stop()
        }
    }

    /// A batch holds `limit` records that can be sent: a run of oversized ones at the front of the
    /// queue can't take every place and leave later changes, deletions included, unsent.
    func testOversizedRecordsDoNotFillTheBatch() throws {
        try withDirectory { directory in
            let big = (1...3).map { index -> Day in
                var day = day("big\(index)", title: "Long notes \(index)")
                day.note = String(repeating: "长", count: 310_000)
                return day
            }
            let small = day("small")
            let gone = day("gone")
            var state = CloudLibraryState()
            try state.updateLocal(days: big + [small, gone], categories: [], inferDeletions: false)
            // Sent once, so deleting it here has to reach the server.
            _ = try state.prepareBatch([.saveRecord(CloudLibraryRecord.day(gone).recordID)], assetDirectory: directory)
            try state.updateLocal(days: big + [small], categories: [], inferDeletions: true)
            let changes = big.map { CKSyncEngine.PendingRecordZoneChange.saveRecord(CloudLibraryRecord.day($0).recordID) }
                + [.saveRecord(CloudLibraryRecord.day(small).recordID), .deleteRecord(CloudLibraryRecord.day(gone).recordID)]

            let batch = try state.prepareBatch(changes, limit: 2, assetDirectory: directory)
            XCTAssertEqual(batch.saves.map(\.recordID), [CloudLibraryRecord.day(small).recordID])
            XCTAssertEqual(batch.deletions, [CloudLibraryRecord.day(gone).recordID])
            XCTAssertEqual(batch.tooLarge, big.map(CloudLibraryRecord.day))
        }
    }

    func testFailedRemoteApplyRetainsDurablePendingAndRetryReplaysBeforeLocalSnapshot() throws {
        enum ApplyError: Error { case diskFull }
        try withDirectory { directory in
            let local = day()
            let remote = day(title: "Remote")
            var state = CloudLibraryState()
            try state.updateLocal(days: [local], categories: [], inferDeletions: false)
            try state.receive(record(remote, directory: directory))
            state.accountChangePending = true // No test is allowed to create a CloudKit connection.
            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)
            let sync = CloudLibrarySync(stateURL: url)
            sync.start(days: [local], categories: []) { _ in throw ApplyError.diskFull }
            XCTAssertNotNil(sync.errorMessage)
            XCTAssertEqual(try CloudLibraryState.read(from: url).pendingRemoteUpdate.upsertedDays, [remote])
            var applied: [Day] = []
            sync.start(days: [local], categories: []) { applied = $0.upsertedDays }
            let persisted = try CloudLibraryState.read(from: url)
            XCTAssertEqual(applied, [remote])
            XCTAssertTrue(persisted.pendingRemoteUpdate.isEmpty)
            XCTAssertEqual(persisted.records[CloudLibraryRecord.day(local).recordName]?.value, .day(remote))
            XCTAssertFalse(persisted.hasPendingChanges)
            XCTAssertEqual(sync.status, .accountChanged)
        }
    }

    func testPendingDownloadDoesNotMaskAnEmptyLibraryAtLaunch() throws {
        try withDirectory { directory in
            let missing = [day("first"), day("second")]
            let received = day("downloaded")
            var state = CloudLibraryState()
            for value in missing { try state.receive(record(value, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            try state.receive(record(received, directory: directory))
            state.hasFetched = true
            state.accountChangePending = true
            let file = directory.appending(path: "state.json")
            try state.write(to: file)

            let sync = CloudLibrarySync(stateURL: file)
            defer { sync.stop() }
            let interrupted = directory.appending(path: "interrupted.json")
            sync.start(days: [], categories: []) { update in
                XCTAssertEqual(update.upsertedDays, [received])
                // Simulate termination after applying the download but before acknowledging it.
                try FileManager.default.copyItem(at: file, to: interrupted)
            }
            let saved = try CloudLibraryState.read(from: file)
            XCTAssertEqual(Set(sync.missingRecordNames), Set(missing.map { CloudLibraryRecord.day($0).recordName }))
            XCTAssertFalse(saved.hasPendingChanges)
            XCTAssertTrue(saved.pendingRemoteUpdate.isEmpty)

            let relaunched = CloudLibrarySync(stateURL: interrupted)
            defer { relaunched.stop() }
            relaunched.start(days: [received], categories: []) { _ in }
            XCTAssertEqual(relaunched.missingDayCount, missing.count)
            XCTAssertFalse(try CloudLibraryState.read(from: interrupted).hasPendingChanges)
        }
    }

    func testPendingInsertsDoNotMaskAPartiallyMissingLibrary() throws {
        try withDirectory { directory in
            let known = (1...6).map { day("known-\($0)") }
            var state = CloudLibraryState()
            for value in known { try state.receive(record(value, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            for id in 1...5 { try state.receive(record(day("new-\(id)"), directory: directory)) }
            state.hasFetched = true
            state.accountChangePending = true
            let file = directory.appending(path: "state.json")
            try state.write(to: file)

            let sync = CloudLibrarySync(stateURL: file)
            defer { sync.stop() }
            sync.start(days: [known[0]], categories: []) { _ in }
            XCTAssertEqual(Set(sync.missingRecordNames), Set(known.dropFirst().map { CloudLibraryRecord.day($0).recordName }))
            XCTAssertFalse(try CloudLibraryState.read(from: file).hasPendingChanges)
        }
    }

    func testFailedCheckpointWriteAfterStartupReplayKeepsMissingDaysOutOfTheDeleteQueue() throws {
        try withDirectory { directory in
            let missing = (1...5).map { day("missing-\($0)") }
            let received = day("downloaded")
            let file = directory.appending(path: "checkpoint")
            var state = CloudLibraryState()
            for value in missing { try state.receive(record(value, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            try state.receive(record(received, directory: directory))
            state.hasFetched = true
            state.accountChangePending = true
            try state.write(to: file)

            let sync = CloudLibrarySync(stateURL: file)
            defer { sync.stop() }
            var local: [Day] = []
            sync.start(days: [], categories: []) { batch in
                local += batch.upsertedDays
                // The library accepted the download, but its acknowledgement cannot replace a directory.
                try FileManager.default.removeItem(at: file)
                try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            }
            XCTAssertEqual(local, [received])
            try FileManager.default.removeItem(at: file)
            let new = day("local edit")
            sync.updateLocal(days: local + [new], categories: [])

            let saved = try CloudLibraryState.read(from: file)
            XCTAssertEqual(sync.missingDayCount, 5)
            XCTAssertEqual(Set(sync.missingRecordNames), Set(missing.map { CloudLibraryRecord.day($0).recordName }))
            XCTAssertFalse(saved.records.values.contains { $0.value == nil && $0.dirty })
            XCTAssertTrue(saved.pendingRemoteUpdate.isEmpty)
            XCTAssertEqual(saved.records[CloudLibraryRecord.day(new).recordName]?.value, .day(new))
        }
    }

    func testFailedStartupDeliveryDoesNotTurnPendingDownloadsIntoDeletions() throws {
        enum ApplyError: Error { case unavailable }
        try withDirectory { directory in
            let known = day("known"), pending = day("downloaded")
            let category = CategoryDefinition(id: "custom.download", name: "Download", icon: "tag", colorToken: .sage, isSystem: false)
            let file = directory.appending(path: "state.json")
            var state = CloudLibraryState()
            try state.receive(record(known, directory: directory))
            state.acknowledgeRemoteUpdate()
            try state.receive(record(pending, directory: directory))
            try state.receive(CloudLibraryRecord.category(category).makeRecord(systemFields: nil, revision: "remote", assetDirectory: directory))
            state.hasFetched = true
            state.accountChangePending = true
            try state.write(to: file)
            let sync = CloudLibrarySync(stateURL: file)
            defer { sync.stop() }
            let unsent = day("unsent")
            sync.start(days: [known, unsent], categories: []) { _ in throw ApplyError.unavailable }
            let checkpoint = try CloudLibraryState.read(from: file)
            XCTAssertEqual(checkpoint.records[CloudLibraryRecord.day(unsent).recordName]?.dirty, true)
            sync.updateLocal(days: [known, unsent, day("new")], categories: [])

            let saved = try CloudLibraryState.read(from: file)
            XCTAssertFalse(saved.records.values.contains { $0.value == nil && $0.dirty })
            XCTAssertEqual(saved.pendingRemoteUpdate.upsertedDays, [pending])
            XCTAssertEqual(saved.pendingRemoteUpdate.upsertedCategories, [category])
            XCTAssertTrue(sync.missingRecordNames.isEmpty)
        }
    }

    func testLocalQueueDoesNotReportSyncSuccessAndCorruptCheckpointIsPreserved() throws {
        try withDirectory { directory in
            let url = directory.appendingPathComponent("state.json")
            let sync = CloudLibrarySync(stateURL: url)
            sync.updateLocal(days: [day()], categories: [])
            XCTAssertEqual(sync.status, .pending)
            XCTAssertNil(sync.lastSentAt)
            XCTAssertNil(sync.lastFetchedAt)
            XCTAssertFalse(sync.isSyncing)
            let corrupt = Data("not a checkpoint".utf8)
            try corrupt.write(to: url)
            let failed = CloudLibrarySync(stateURL: url)
            failed.updateLocal(days: [], categories: [])
            XCTAssertEqual(failed.status, .failed)
            XCTAssertNotNil(failed.errorMessage)
            XCTAssertEqual(try Data(contentsOf: url), corrupt)
        }
    }

    func testAssetCleanupKeepsDirtyAndInFlightRevisions() throws {
        try withDirectory { directory in
            let value = CloudLibraryRecord.day(day(photo: Data([1, 2, 3])))
            let sent = try value.makeRecord(systemFields: nil, revision: "sent", assetDirectory: directory)
            let dirty = try value.makeRecord(systemFields: nil, revision: "dirty", assetDirectory: directory)
            let uploading = try value.makeRecord(systemFields: nil, revision: "in-flight", assetDirectory: directory)
            let sentURL = try XCTUnwrap((sent["photo"] as? CKAsset)?.fileURL)
            let dirtyURL = try XCTUnwrap((dirty["photo"] as? CKAsset)?.fileURL)
            let uploadingURL = try XCTUnwrap((uploading["photo"] as? CKAsset)?.fileURL)
            try CloudLibraryRecord.removeUnusedAssets(in: directory, keeping: [dirtyURL, uploadingURL])
            XCTAssertFalse(FileManager.default.fileExists(atPath: sentURL.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: dirtyURL.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: uploadingURL.path))
        }
    }

    /// A record this version can't read, from a newer schema or with a value it doesn't know, is set
    /// aside rather than failing its batch, which would keep the change token from ever advancing.
    func testUnreadableRecordsAreSetAsideWhileTheRestArrive() throws {
        try withDirectory { directory in
            let known = day("known", title: "Known")
            let knownName = CloudLibraryRecord.day(known).recordName
            var state = CloudLibraryState()
            try state.receive(record(known, directory: directory))
            state.acknowledgeRemoteUpdate()

            let future = try futureSchemaRecord(day("future"), directory: directory)
            let readable = day("readable", title: "Readable")
            for fetched in [try recordWithUnknownCover(day("known", title: "Newer"), directory: directory),
                            future, try record(readable, directory: directory)] {
                try state.receiveIfReadable(fetched, appVersion: "1.0 (376)")
            }

            XCTAssertEqual(state.pendingRemoteUpdate.upsertedDays, [readable])
            XCTAssertTrue(state.pendingRemoteUpdate.recoveryDays.isEmpty)
            // The known day keeps the version it was based on.
            XCTAssertEqual(state.records[knownName]?.value, .day(known))
            XCTAssertEqual(state.records[knownName]?.serverFingerprint, try CloudLibraryRecord.day(known).fingerprint())
            XCTAssertNil(state.records[future.recordID.recordName])
            XCTAssertEqual(state.unreadable, [knownName: "1.0 (376)", future.recordID.recordName: "1.0 (376)"])
        }
    }

    /// A photo that hasn't finished downloading still fails the batch, so the next fetch reads it.
    func testPhotoStillDownloadingIsNotSetAside() throws {
        try withDirectory { directory in
            let downloading = try record(day(photo: Data([1, 2, 3])), directory: directory)
            downloading["photo"] = nil
            var state = CloudLibraryState()
            XCTAssertThrowsError(try state.receiveIfReadable(downloading, appVersion: "1.0 (376)"))
            XCTAssertTrue(state.unreadable.isEmpty)
        }
    }

    /// An edit isn't sent over a version this one can't read, even once a refused save hands that
    /// version back; deleting the day is still sent, as the user asked.
    func testEditToAnUnreadableRecordWaitsUnsent() throws {
        try withDirectory { directory in
            let edited = day("known", title: "Edited here")
            let id = CloudLibraryRecord.day(edited).recordID
            var state = CloudLibraryState()
            try state.receive(record(day("known", title: "Known"), directory: directory))
            state.acknowledgeRemoteUpdate()
            try state.updateLocal(days: [edited], categories: [], inferDeletions: true)
            XCTAssertEqual(try state.prepareBatch([.saveRecord(id)], assetDirectory: directory).saves.count, 1)

            try state.receiveIfReadable(recordWithUnknownCover(day("known", title: "Newer"), directory: directory),
                                        forceServer: true, appVersion: "1.0 (376)")
            XCTAssertEqual(state.records[id.recordName]?.value, .day(edited))
            XCTAssertTrue(state.records[id.recordName]?.dirty == true)
            XCTAssertTrue(try state.prepareBatch([.saveRecord(id)], assetDirectory: directory).saves.isEmpty)

            try state.updateLocal(days: [], categories: [], inferDeletions: true)
            XCTAssertEqual(try state.prepareBatch([.deleteRecord(id)], assetDirectory: directory).deletions, [id])
            state.acknowledgeDeletion(id)
            XCTAssertTrue(state.unreadable.isEmpty)
        }
    }

    /// A record set aside that is then deleted remotely no longer counts, though this device never
    /// read it.
    func testRemoteDeletionClearsAnUnreadableRecord() throws {
        try withDirectory { directory in
            let future = try futureSchemaRecord(day("future"), directory: directory)
            var state = CloudLibraryState()
            try state.receiveIfReadable(future, appVersion: "1.0 (376)")
            state.receiveDeletion(future.recordID)
            XCTAssertTrue(state.unreadable.isEmpty)
            XCTAssertTrue(state.pendingRemoteUpdate.isEmpty)
        }
    }

    /// The first engine of an updated app fetches the whole zone again, once, so records an earlier
    /// version set aside are read by one that may understand them.
    func testAnUpdateFetchesUnreadableRecordsAgain() throws {
        try withDirectory { directory in
            let newer = try recordWithUnknownCover(day("known"), directory: directory)
            var state = CloudLibraryState()
            try state.receiveIfReadable(newer, appVersion: "1.0 (376)")
            XCTAssertFalse(state.retryUnreadable(appVersion: "1.0 (376)"))

            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)
            state = try CloudLibraryState.read(from: url)
            XCTAssertEqual(state.unreadable, [newer.recordID.recordName: "1.0 (376)"])
            XCTAssertTrue(state.retryUnreadable(appVersion: "1.1 (400)"))
            XCTAssertFalse(state.retryUnreadable(appVersion: "1.1 (400)"))

            // Still unreadable: set aside again, without fetching everything on every launch.
            try state.receiveIfReadable(newer, appVersion: "1.1 (400)")
            XCTAssertFalse(state.retryUnreadable(appVersion: "1.1 (400)"))
            try state.receiveIfReadable(record(day("known"), directory: directory), appVersion: "1.1 (400)")
            XCTAssertTrue(state.unreadable.isEmpty)
            XCTAssertEqual(state.pendingRemoteUpdate.upsertedDays, [day("known")])
        }
    }

    /// 数据与同步 counts the records set aside, in the app's language.
    func testUnreadableRecordsAreCountedInTheAppsLanguage() throws {
        try withDirectory { directory in
            var state = CloudLibraryState()
            for id in ["first", "second"] {
                try state.receiveIfReadable(futureSchemaRecord(day(id), directory: directory), appVersion: "1.0 (376)")
            }
            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)
            XCTAssertNil(CloudLibrarySync(stateURL: directory.appendingPathComponent("empty.json")).unreadableMessage)
            let sync = CloudLibrarySync(stateURL: url, appVersion: "1.0 (376)")
            XCTAssertEqual(sync.unreadableCount, 2)
            withLanguage("en") {
                XCTAssertEqual(sync.unreadableMessage, "2 iCloud records can’t be read by this version and may come from a newer version of Days Remember. They will be read again after you update the app; everything else keeps syncing.")
            }
            try withLanguage("zh-Hant") {
                let message = try XCTUnwrap(sync.unreadableMessage)
                XCTAssertTrue(message.hasPrefix("有 2 筆 iCloud 記錄"), message)
            }
        }
    }

    // MARK: Merging, missing records and the deletion hold

    /// A day as the server holds it, received and applied, with a local edit made from it.
    private func syncedState(_ server: Day, directory: URL) throws -> CloudLibraryState {
        var state = CloudLibraryState()
        try state.receive(record(server, directory: directory))
        state.acknowledgeRemoteUpdate()
        state.hasFetched = true
        return state
    }

    func testServerChangeKeepsTheLocalEditToAnotherField() throws {
        try withDirectory { directory in
            let original = day()
            var edited = original
            edited.note = "Written offline"
            var moved = original
            moved.date = Date(timeIntervalSince1970: 1_800_000_000)
            var state = try syncedState(original, directory: directory)
            try state.updateLocal(days: [edited], categories: [], inferDeletions: true)
            let name = CloudLibraryRecord.day(original).recordName
            let sentBefore = state.records[name]?.revision

            try state.receive(record(moved, directory: directory))
            var merged = moved
            merged.note = edited.note
            XCTAssertEqual(state.records[name]?.value, .day(merged))
            XCTAssertTrue(state.records[name]?.dirty == true, "The merge still has to go up")
            XCTAssertNotEqual(state.records[name]?.revision, sentBefore)
            XCTAssertEqual(state.pendingRemoteUpdate.upsertedDays, [merged])
            XCTAssertTrue(state.pendingRemoteUpdate.recoveryDays.isEmpty, "Nothing of the edit was lost")
            XCTAssertEqual(state.records[name]?.base, .day(moved))

            // Applying the merge locally doesn't mark it as what the server holds.
            state.acknowledgeRemoteUpdate()
            XCTAssertTrue(state.records[name]?.dirty == true)
        }
    }

    func testServerChangeWithoutALocalEditStaysClean() throws {
        try withDirectory { directory in
            let original = day()
            var state = try syncedState(original, directory: directory)
            let changed = day(title: "Changed elsewhere")
            try state.receive(record(changed, directory: directory))
            state.acknowledgeRemoteUpdate()
            let name = CloudLibraryRecord.day(original).recordName
            XCTAssertEqual(state.records[name]?.value, .day(changed))
            XCTAssertFalse(state.hasPendingChanges)
        }
    }

    func testRejectedSaveMergesOntoTheServersVersion() throws {
        try withDirectory { directory in
            let original = day()
            var state = try syncedState(original, directory: directory)
            var edited = original
            edited.location = "Kyoto"
            try state.updateLocal(days: [edited], categories: [], inferDeletions: true)
            let name = CloudLibraryRecord.day(original).recordName
            let batch = try state.prepareBatch([.saveRecord(CloudLibraryRecord.day(edited).recordID)], assetDirectory: directory)
            XCTAssertEqual(batch.saves.count, 1)
            XCTAssertEqual(state.records[name]?.sentValue, .day(edited))

            // Another device renamed it first, so the server refuses the save and returns its copy.
            let renamed = day(title: "Renamed elsewhere")
            try state.receive(record(renamed, directory: directory), forceServer: true)
            var merged = renamed
            merged.location = "Kyoto"
            XCTAssertEqual(state.records[name]?.value, .day(merged))
            XCTAssertTrue(state.records[name]?.dirty == true)
        }
    }

    func testAcknowledgedSaveBecomesTheMergeBase() throws {
        try withDirectory { directory in
            let first = day()
            var state = CloudLibraryState()
            try state.updateLocal(days: [first], categories: [], inferDeletions: false)
            let name = CloudLibraryRecord.day(first).recordName
            let batch = try state.prepareBatch([.saveRecord(CloudLibraryRecord.day(first).recordID)], assetDirectory: directory)
            try state.acknowledgeSave(try XCTUnwrap(batch.saves.first))
            XCTAssertEqual(state.records[name]?.base, .day(first))
            XCTAssertNil(state.records[name]?.sentValue)
        }
    }

    func testUnknownItemResendsANewRecordButDeletesAKnownOne() throws {
        try withDirectory { directory in
            let unsent = day("unsent")
            let known = day("known")
            var state = try syncedState(known, directory: directory)
            try state.updateLocal(days: [known, unsent], categories: [], inferDeletions: true)
            let unsentID = CloudLibraryRecord.day(unsent).recordID
            _ = try state.prepareBatch([.saveRecord(unsentID)], assetDirectory: directory)

            state.receiveMissing(unsentID)
            XCTAssertEqual(state.records[unsentID.recordName]?.value, .day(unsent))
            XCTAssertTrue(state.records[unsentID.recordName]?.dirty == true)
            XCTAssertNil(state.records[unsentID.recordName]?.sentRevision)
            XCTAssertTrue(state.pendingRemoteUpdate.deletedDayIDs.isEmpty)

            state.receiveMissing(CloudLibraryRecord.day(known).recordID)
            XCTAssertEqual(state.pendingRemoteUpdate.deletedDayIDs, [known.id])
        }
    }

    func testOnlyALibraryMissingMostOfICloudHoldsItsDeletions() throws {
        try withDirectory { directory in
            let days = (1...10).map { day("day-\($0)") }
            var state = CloudLibraryState()
            for day in days { try state.receive(record(day, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            XCTAssertEqual(state.missingMost(days: [], categories: []).count, 10)
            XCTAssertTrue(state.missingMost(days: days, categories: []).isEmpty)
            XCTAssertTrue(state.missingMost(days: Array(days.dropFirst(4)), categories: []).isEmpty,
                          "Four of ten could have been deleted on purpose")
            XCTAssertEqual(state.missingMost(days: Array(days.prefix(5)), categories: []).count, 5)
            XCTAssertTrue(CloudLibraryState().missingMost(days: [], categories: []).isEmpty)
        }
    }

    func testEmptyLibraryAtLaunchHoldsDeletionsUntilTheUserDecides() throws {
        try withDirectory { directory in
            let days = [day("first"), day("second")]
            var state = CloudLibraryState()
            for day in days { try state.receive(record(day, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            state.accountChangePending = true // No test is allowed to create a CloudKit connection.
            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)

            let sync = CloudLibrarySync(stateURL: url)
            var applied: [CloudLibraryUpdate] = []
            sync.start(days: [], categories: []) { applied.append($0) }
            XCTAssertEqual(sync.missingDayCount, 2)
            XCTAssertNotNil(sync.missingMessage)
            XCTAssertNotNil(sync.attentionSummary)
            var persisted = try CloudLibraryState.read(from: url)
            XCTAssertFalse(persisted.hasPendingChanges, "No deletion is queued while it's held")

            // A day added meanwhile still syncs.
            let added = day("added")
            sync.updateLocal(days: [added], categories: [])
            persisted = try CloudLibraryState.read(from: url)
            XCTAssertTrue(persisted.records[CloudLibraryRecord.day(added).recordName]?.dirty == true)
            XCTAssertEqual(persisted.records.values.filter { $0.value == nil }.count, 0)

            sync.restoreMissing()
            XCTAssertEqual(Set(applied.last?.upsertedDays.map(\.id) ?? []), ["first", "second"])
            XCTAssertEqual(sync.missingDayCount, 0)
            persisted = try CloudLibraryState.read(from: url)
            XCTAssertFalse(persisted.records[CloudLibraryRecord.day(days[0]).recordName]?.dirty ?? true)
            XCTAssertNil(persisted.missingHold)
        }
    }

    func testConfirmingTheMissingDaysDeletesThemEverywhere() throws {
        try withDirectory { directory in
            let days = [day("first"), day("second")]
            var state = CloudLibraryState()
            for day in days { try state.receive(record(day, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            state.accountChangePending = true
            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)

            let sync = CloudLibrarySync(stateURL: url)
            sync.start(days: [], categories: []) { _ in }
            sync.confirmMissingDeletions(sync.missingRecordNames)
            XCTAssertEqual(sync.missingDayCount, 0)
            let persisted = try CloudLibraryState.read(from: url)
            for day in days {
                let entry = persisted.records[CloudLibraryRecord.day(day).recordName]
                XCTAssertNil(entry?.value)
                XCTAssertTrue(entry?.dirty == true)
            }
        }
    }

    func testConfirmingMissingDaysPreservesAnInterveningFetch() throws {
        try verifyInterveningFetch(relaunch: false)
    }

    func testFourRemainingMissingDaysStillRequireConfirmationAfterRelaunch() throws {
        try verifyInterveningFetch(relaunch: true)
    }

    private func verifyInterveningFetch(relaunch: Bool) throws {
        try withDirectory { directory in
            let missing = (1...5).map { day("missing-\($0)") }
            let kept = day("kept")
            var state = CloudLibraryState()
            for value in missing + [kept] { try state.receive(record(value, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            state.accountChangePending = true
            let url = directory.appending(path: "state.json")
            try state.write(to: url)

            var sync = CloudLibrarySync(stateURL: url)
            defer { sync.stop() }
            var applied = CloudLibraryUpdate()
            sync.start(days: [kept], categories: []) { applied = $0 }
            XCTAssertEqual(sync.missingDayCount, 5)

            let presented = sync.missingRecordNames
            let added = day("new")
            let edited = day("kept", title: "Updated on the other device")
            let returned = day("missing-1", title: "Returned during confirmation")
            try sync.receiveFetchedRecords([added, edited, returned].map { try record($0, directory: directory) },
                                           deletions: [])
            XCTAssertEqual(Set(applied.upsertedDays.map(\.id)), [added.id, edited.id, returned.id])
            XCTAssertEqual(sync.missingDayCount, 4)
            if relaunch {
                sync = CloudLibrarySync(stateURL: url)
                sync.start(days: [added, edited, returned], categories: []) { _ in }
                XCTAssertEqual(sync.missingDayCount, 4)
            }
            let expected = Set(missing.dropFirst().map { CloudLibraryRecord.day($0).recordName })
            XCTAssertEqual(Set(sync.missingRecordNames), expected)
            let before = try CloudLibraryState.read(from: url)
            XCTAssertEqual(Set(before.missingHold?.records ?? []), expected)
            XCTAssertFalse(before.records.values.contains { $0.value == nil && $0.dirty })
            sync.confirmMissingDeletions(relaunch ? sync.missingRecordNames : presented)

            let saved = try CloudLibraryState.read(from: url)
            XCTAssertNil(saved.missingHold)
            XCTAssertEqual(Set(saved.records.values.filter { $0.dirty && $0.value == nil }.map(\.id)),
                           Set(missing.dropFirst().map(\.id)))
            for value in [added, edited, returned] {
                let entry = try XCTUnwrap(saved.records[CloudLibraryRecord.day(value).recordName])
                XCTAssertEqual(entry.value, .day(value))
                XCTAssertFalse(entry.dirty)
            }
        }
    }

    func testConfirmingANewAccountDropsHeldRecordsWhileTheSameAccountKeepsThem() throws {
        try withDirectory { directory in
            let local = day("present"), absent = day("only-in-previous-account")
            let absentName = CloudLibraryRecord.day(absent).recordName
            var state = CloudLibraryState()
            XCTAssertTrue(state.acceptAccount("previous-account"))
            for value in [local, absent] { try state.receive(record(value, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            state.missingHold = MissingDaysHold(missing: [absentName])
            state.accountChangePending = true
            XCTAssertTrue(state.acceptAccount("previous-account", confirmed: true))
            XCTAssertEqual(state.missingHold?.records, [absentName])

            XCTAssertTrue(state.acceptAccount("new-account", confirmed: true))
            XCTAssertNil(state.missingHold)
            XCTAssertNil(state.records[absentName])
            XCTAssertEqual(state.records[CloudLibraryRecord.day(local).recordName]?.dirty, true)
        }
    }

    func testCategoryOnlyHoldRemainsVisibleAndActionableWhenTheDayReturns() throws {
        try withDirectory { directory in
            let returned = day("returned")
            let category = CategoryDefinition(id: "custom.held", name: "Held", icon: "tag", colorToken: .sage, isSystem: false)
            let cloudCategory = CloudLibraryRecord.category(category)
            var state = CloudLibraryState()
            try state.receive(record(returned, directory: directory))
            try state.receive(cloudCategory.makeRecord(systemFields: nil, revision: "category", assetDirectory: directory))
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            state.accountChangePending = true
            let url = directory.appending(path: "state.json")
            try state.write(to: url)
            var sync = CloudLibrarySync(stateURL: url)
            defer { sync.stop() }
            sync.start(days: [], categories: []) { _ in }
            @MainActor func checkMessage(days: Int) {
                for (language, expected) in [("en", "\(days) in Days, 1 in Categories"),
                                             ("zh-Hans", "日子 \(days) 个，分类 1 个"),
                                             ("zh-Hant", "日子 \(days) 個，分類 1 個")] {
                    withLanguage(language) {
                        XCTAssertTrue(sync.missingMessage?.contains(expected) == true, language)
                        XCTAssertNotNil(sync.attentionSummary)
                    }
                }
            }
            checkMessage(days: 1)

            sync.updateLocal(days: [returned], categories: [])
            sync = CloudLibrarySync(stateURL: url)
            sync.start(days: [returned], categories: []) { _ in }
            checkMessage(days: 0)
            XCTAssertEqual(sync.missingRecordNames, [cloudCategory.recordName])
            sync.confirmMissingDeletions(sync.missingRecordNames)
            XCTAssertNil(sync.missingMessage)
            let saved = try CloudLibraryState.read(from: url)
            XCTAssertNil(saved.missingHold)
            XCTAssertEqual(saved.records.values.filter { $0.dirty && $0.value == nil }.map(\.id), [category.id])
        }
    }

    func testDaysThatComeBackEndTheHold() throws {
        try withDirectory { directory in
            let days = [day("first"), day("second")]
            var state = CloudLibraryState()
            for day in days { try state.receive(record(day, directory: directory)) }
            state.acknowledgeRemoteUpdate()
            state.hasFetched = true
            state.accountChangePending = true
            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)

            let sync = CloudLibrarySync(stateURL: url)
            sync.start(days: [], categories: []) { _ in }
            XCTAssertEqual(sync.missingDayCount, 2)
            sync.updateLocal(days: [days[0]], categories: [])
            XCTAssertEqual(sync.missingDayCount, 1)
            sync.updateLocal(days: days, categories: [])
            XCTAssertEqual(sync.missingDayCount, 0)
            XCTAssertNil(sync.missingMessage)

            // With nothing held, confirming has nothing to delete.
            sync.confirmMissingDeletions(sync.missingRecordNames)
            let persisted = try CloudLibraryState.read(from: url)
            for day in days { XCTAssertNotNil(persisted.records[CloudLibraryRecord.day(day).recordName]?.value) }
        }
    }

    func testUnreadableCheckpointCanBeReset() throws {
        try withDirectory { directory in
            let url = directory.appendingPathComponent("state.json")
            try Data("not a checkpoint".utf8).write(to: url)
            let sync = CloudLibrarySync(stateURL: url)
            XCTAssertTrue(sync.checkpointUnreadable)
            sync.updateLocal(days: [day("edit while unreadable")], categories: [])
            XCTAssertEqual(try Data(contentsOf: url), Data("not a checkpoint".utf8))
            withLanguage("zh-Hans") { XCTAssertEqual(sync.attentionSummary, "需要处理") }
            try sync.resetUnreadableCheckpoint()
            XCTAssertFalse(sync.checkpointUnreadable)
            XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("state.unreadable.json")),
                           Data("not a checkpoint".utf8))
            sync.updateLocal(days: [day()], categories: [])
            XCTAssertEqual(sync.status, .pending)
            XCTAssertTrue(try CloudLibraryState.read(from: url).hasPendingChanges)
        }
    }

    func testRetryAfterCheckpointWriteFailureKeepsSubsequentLocalEdits() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let parent = directory.appendingPathComponent("checkpoint")
        let url = parent.appendingPathComponent("state.json")
        var initial = CloudLibraryState()
        initial.zoneWasDeleted = true // Even a signed device must not connect to CloudKit in this test.
        try initial.write(to: url)
        let sync = CloudLibrarySync(stateURL: url)
        defer { sync.stop() }
        try FileManager.default.removeItem(at: parent)
        try Data().write(to: parent)
        let first = day("first"), second = day("second")
        sync.start(days: [first], categories: []) { _ in }
        XCTAssertEqual(sync.status, .failed)
        XCTAssertFalse(sync.checkpointUnreadable)
        var edited = first
        edited.title = "Edited after storage failed"
        sync.updateLocal(days: [edited, second], categories: [])
        try FileManager.default.removeItem(at: parent)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

        await sync.syncNow()
        let saved = try CloudLibraryState.read(from: url)
        for value in [edited, second] {
            let entry = try XCTUnwrap(saved.records[CloudLibraryRecord.day(value).recordName])
            XCTAssertEqual(entry.value, .day(value))
            XCTAssertTrue(entry.dirty)
        }
    }

    func testPausedSyncIsSummarisedForTheMeTab() throws {
        try withDirectory { directory in
            var state = CloudLibraryState()
            state.accountChangePending = true
            let url = directory.appendingPathComponent("state.json")
            try state.write(to: url)
            withLanguage("en") {
                XCTAssertEqual(CloudLibrarySync(stateURL: url).attentionSummary, "Sync Paused")
                XCTAssertNil(CloudLibrarySync(stateURL: directory.appendingPathComponent("new.json")).attentionSummary)
            }
        }
    }

}
