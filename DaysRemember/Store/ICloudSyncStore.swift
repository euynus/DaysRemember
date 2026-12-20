import Foundation

protocol SettingsKeyValueStore: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
    @discardableResult func synchronize() -> Bool
}

extension NSUbiquitousKeyValueStore: SettingsKeyValueStore {}

@MainActor
final class ICloudSyncStore {
    static let shared = ICloudSyncStore()

    enum Key {
        static let settings = "icloud.settings.v1"
    }

    enum Change {
        case values(Set<String>?), settingsDeleted, accountChanged
    }

    struct RemoteValue<Value> {
        var value: Value
        var updatedAt: TimeInterval
        var deviceID: String
    }

    private struct Envelope<Value: Codable>: Codable {
        var updatedAt: TimeInterval
        var deviceID: String
        var value: Value
    }

    private let store: any SettingsKeyValueStore
    private let defaults: UserDefaults
    private let accountKey = "icloud.settingsAccount"
    private let deviceIDKey = "icloud.deviceID"
    private let maxEnvelopeBytes = 950_000
    private var observer: NSObjectProtocol?
    private var handlers: [UUID: (Change) -> Void] = [:]
    init(store: any SettingsKeyValueStore = NSUbiquitousKeyValueStore.default,
         defaults: UserDefaults = SharedStorage.defaults) {
        self.store = store
        self.defaults = defaults
    }

    /// Called before enabling the library, while the old first-sync marker still reflects
    /// previous use. A legacy local-only edit has a timestamp but no pending flag.
    func prepareLegacyLocalSettings() {
        let key = Key.settings
        guard localTimestamp(for: key) > 0, defaults.object(forKey: pendingKey(for: key)) == nil,
              defaults.string(forKey: accountKey) == nil, defaults.string(forKey: deviceIDKey) == nil,
              !defaults.bool(forKey: DayStore.migrationDecidedKey) else { return }
        defaults.set(true, forKey: pendingKey(for: key))
    }

    /// Settings timestamps and unsent edits from a different account must not take
    /// precedence over the current account's settings.
    func useAccount(_ account: String, previousAccount: String? = nil) {
        // Older installations identify the settings' owner through the CloudKit checkpoint.
        let previous = defaults.string(forKey: accountKey) ?? previousAccount
        if previous != account && (previous != nil || !defaults.bool(forKey: pendingKey(for: Key.settings))) {
            clearLocalVersion(for: Key.settings)
        }
        defaults.set(account, forKey: accountKey)
    }

    var deviceID: String {
        if let existing = defaults.string(forKey: deviceIDKey) {
            return existing
        }
        let created = UUID().uuidString
        defaults.set(created, forKey: deviceIDKey)
        return created
    }

    @discardableResult
    func addChangeHandler(_ handler: @escaping (Change) -> Void) -> UUID {
        startObserving()
        let token = UUID()
        handlers[token] = handler
        store.synchronize()
        return token
    }

    func removeChangeHandler(_ token: UUID) {
        handlers[token] = nil
        if handlers.isEmpty, let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }

    /// Removes everything this app keeps in iCloud key-value storage: the settings.
    func removeAll() {
        store.removeObject(forKey: Key.settings)
        clearLocalVersion(for: Key.settings)
        store.synchronize()
    }

    private func clearLocalVersion(for key: String) {
        defaults.removeObject(forKey: localTimestampKey(for: key))
        defaults.removeObject(forKey: pendingKey(for: key))
    }

    func localTimestamp(for key: String) -> TimeInterval {
        defaults.double(forKey: localTimestampKey(for: key))
    }

    func noteLocalWrite(for key: String, updatedAt: TimeInterval, pending: Bool = false) {
        defaults.set(updatedAt, forKey: localTimestampKey(for: key))
        defaults.set(pending, forKey: pendingKey(for: key))
    }

    @discardableResult
    func push<Value: Codable>(_ value: Value, for key: String,
                              updatedAt: TimeInterval = Date.now.timeIntervalSinceReferenceDate) -> Bool {
        let envelope = Envelope(updatedAt: updatedAt, deviceID: deviceID, value: value)
        guard let data = try? JSONEncoder().encode(envelope),
              data.count <= maxEnvelopeBytes else {
            return false
        }

        store.set(data, forKey: key)
        noteLocalWrite(for: key, updatedAt: updatedAt)
        store.synchronize()
        return true
    }

    func remoteValue<Value: Codable>(for key: String, as type: Value.Type = Value.self) -> RemoteValue<Value>? {
        guard let data = store.object(forKey: key) as? Data,
              let envelope = try? JSONDecoder().decode(Envelope<Value>.self, from: data) else {
            return nil
        }
        return RemoteValue(value: envelope.value, updatedAt: envelope.updatedAt, deviceID: envelope.deviceID)
    }

    /// Pull-then-push reconciliation: prefer a newer remote (via `pull`); else push the
    /// local value if its mirrored timestamp beats the remote's.
    func reconcile<Value: Codable>(_ value: Value, for key: String, pull: () -> Bool) {
        if pull() { return }
        guard let remote: RemoteValue<Value> = remoteValue(for: key) else {
            // A timestamp mirrored from a previous sync is not a new edit. In
            // particular, do not recreate a settings record another device deleted.
            if defaults.bool(forKey: pendingKey(for: key)), store.object(forKey: key) == nil {
                push(value, for: key, updatedAt: localTimestamp(for: key))
            }
            return
        }
        let localTimestamp = localTimestamp(for: key)
        if localTimestamp > remote.updatedAt + 0.001 {
            push(value, for: key, updatedAt: localTimestamp)
        }
    }

    private func startObserving() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { [weak self] notification in
            let keys = Self.changedKeys(from: notification)
            let reason = notification.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
            Task { @MainActor [weak self] in
                self?.notifyHandlers(changedKeys: keys, reason: reason)
            }
        }
    }

    private func notifyHandlers(changedKeys: Set<String>?, reason: Int?) {
        guard !handlers.isEmpty else { return }
        let change: Change
        if reason == NSUbiquitousKeyValueStoreAccountChange {
            change = .accountChanged
        } else if reason == NSUbiquitousKeyValueStoreServerChange,
                  changedKeys?.contains(Key.settings) == true, store.object(forKey: Key.settings) == nil {
            clearLocalVersion(for: Key.settings)
            change = .settingsDeleted
        } else {
            change = .values(changedKeys)
        }
        for handler in handlers.values { handler(change) }
    }

    private func localTimestampKey(for key: String) -> String {
        "icloud.localTimestamp.\(key)"
    }

    private func pendingKey(for key: String) -> String { "icloud.pending.\(key)" }

    private nonisolated static func changedKeys(from notification: Notification) -> Set<String>? {
        guard let keys = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String],
              !keys.isEmpty else {
            return nil
        }
        return Set(keys)
    }
}
