import SwiftUI
import UniformTypeIdentifiers

struct DataManagementView: View {
    @Environment(DayStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var cloud = CloudLibrarySync.shared
    @Environment(DataManagementSession.self) private var session
    @State private var importing = false
    @State private var confirmRecovery = false
    @State private var confirmRawCopyDeletion = false
    @State private var confirmAccountChange = false
    @State private var confirmReupload = false
    @State private var confirmMissingDeletion = false
    @State private var missingRecordsToDelete: [String] = []
    @State private var confirmCheckpointReset = false
    @State private var confirmSyncOff = false
    @State private var confirmCloudDeletion = false
    @State private var confirmInternalCleanup = false

    var body: some View {
        NavigationStack {
            dataForm
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("数据与同步")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if store.loadError == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("关闭", systemImage: "xmark") { dismiss() }
                            .labelStyle(.iconOnly)
                    }
                }
            }
            .fileExporter(isPresented: Binding(get: { session.activity.exportDocument != nil },
                                               set: { if !$0 { session.activity.finishExport() } }),
                          document: session.activity.exportDocument, contentType: .json,
                          defaultFilename: session.activity.exportFilename) { result in
                switch result {
                case .success: session.message = String(localized: "备份已导出。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                case .failure(let error): session.message = error.localizedDescription
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                readBackup(result)
            }
            .alert("数据与同步", isPresented: Binding(
                get: { session.message != nil }, set: { if !$0 { session.message = nil } }
            )) {
                Button("好", role: .cancel) { session.message = nil }
            } message: { Text(session.message ?? "") }
        }
        .tint(Theme.accent)
    }

    private var dataForm: some View {
        Form {
            if let error = store.loadError ?? store.saveError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.accent)
                    Button("导出原始数据", systemImage: "square.and.arrow.up") {
                        prepareExport(name: String(localized: "时光原始数据", bundle: AppLocalization.bundle, locale: AppLocalization.locale), data: { try store.exportOriginalData() })
                    }
                    .disabled(session.activity.isBusy)
                }
            }
            cloudSection
                .listRowBackground(Theme.card)
            backupSection
                .listRowBackground(Theme.card)
            Section {
                NavigationLink {
                    RecentlyDeletedView()
                } label: {
                    Label("最近删除（\(store.deletedDays.count)）", systemImage: "trash")
                }
                .disabled(store.loadError != nil)
            } footer: {
                Text("最近删除和同步保留版本在本机保留 30 天。它们和本机副本用于在这台设备上恢复数据，不参与跨设备同步。")
            }
        }
    }

    private var syncsWithICloud: Bool { settings.syncChoice == .iCloud }

    /// Turning sync off asks first; turning it on is the choice the user just made.
    private var syncToggle: Binding<Bool> {
        Binding(get: { syncsWithICloud }, set: { on in
            if on { CloudSyncControl.choose(.iCloud, store: store, settings: settings) }
            else { confirmSyncOff = true }
        })
    }

    private var cloudSection: some View {
        Section {
            Toggle(isOn: syncToggle) {
                Label("iCloud 同步", systemImage: "icloud")
            }
            .disabled(store.loadError != nil || session.activity.isBusy)
            .confirmationDialog("关闭 iCloud 同步？", isPresented: $confirmSyncOff, titleVisibility: .visible) {
                Button("关闭同步", role: .destructive) {
                    CloudSyncControl.choose(.localOnly, store: store, settings: settings)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("关闭后，这台设备将停止与 iCloud 同步，本机与云端现有的数据都会保留。重新开启后，两端记录会自动合并；若同一个日子在两边都有修改，将以 iCloud 版本为准，本机版本会保留在「同步保留版本」中。")
            }
            if syncsWithICloud { syncDetails }
            NavigationLink {
                SyncConflictsView()
            } label: {
                Label("同步保留版本（\(store.syncConflicts.count)）", systemImage: "clock.arrow.circlepath")
            }
            .disabled(store.loadError != nil)
            Button("删除 iCloud 中的数据", systemImage: "icloud.slash", role: .destructive) {
                confirmCloudDeletion = true
            }
            .disabled(session.activity.isBusy || CloudSyncControl.isAutomated)
            .confirmationDialog("删除 iCloud 中的数据？", isPresented: $confirmCloudDeletion, titleVisibility: .visible) {
                Button("删除", role: .destructive) { deleteCloudData() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将删除时光同步到 iCloud 的日子、分类、照片和设置。各设备保留本机日子。这台设备关闭同步，其他设备暂停同步。iCloud 设备备份由 iOS 单独管理。删除后无法撤销。")
            }
            if case .deletingCloudData = session.activity { ProgressView("正在删除 iCloud 中的数据") }
        } header: {
            Text("iCloud")
                .font(Theme.sans(15, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .textCase(nil)
        } footer: {
            Text(syncsWithICloud
                 ? "日子、分类、笔记、地点、照片和提醒设置同步到你自己 iCloud 账户的私有空间，开发者无法访问。"
                 : "「仅本机使用」会关闭时光的跨设备同步。如果你允许 iOS 备份时光，iCloud 设备备份仍可能包含本机数据。")
        }
    }

    /// Status and recovery actions, shown only while this device syncs.
    @ViewBuilder
    private var syncDetails: some View {
        Text(cloud.statusMessage).foregroundStyle(Theme.ink2)
        if let error = store.syncPreparationError {
            Text(error).foregroundStyle(Theme.accent)
        }
        if let error = cloud.errorMessage {
            Text(error).foregroundStyle(Theme.accent)
        }
        if let notice = cloud.oversizedMessage {
            Text(notice).foregroundStyle(Theme.accent)
        }
        if let notice = cloud.unreadableMessage {
            Text(notice).foregroundStyle(Theme.accent)
        }
        if let notice = cloud.missingMessage {
            Text(notice).foregroundStyle(Theme.accent)
            let restoreTitle: LocalizedStringKey = cloud.missingCategoryCount > 0 ? "从 iCloud 恢复这些记录" : "从 iCloud 恢复这些日子"
            Button(restoreTitle, systemImage: "icloud.and.arrow.down") { cloud.restoreMissing() }
            let includesCategories = missingRecordsToDelete.contains { $0.hasPrefix("LibraryCategory.") }
            let confirmTitle: LocalizedStringKey = includesCategories ? "在所有设备上删除这些记录？" : "在所有设备上删除这些日子？"
            Button("在所有设备上删除", systemImage: "trash", role: .destructive) {
                missingRecordsToDelete = cloud.missingRecordNames
                confirmMissingDeletion = true
            }
                .confirmationDialog(confirmTitle, isPresented: $confirmMissingDeletion, titleVisibility: .visible) {
                    Button("删除", role: .destructive) { cloud.confirmMissingDeletions(missingRecordsToDelete) }
                    Button("取消", role: .cancel) {}
                } message: {
                    if includesCategories {
                        Text("其他设备会收到删除。被删除的日子会移到「最近删除」，被删除的分类会保留在「同步保留版本」中，期限均为 30 天。")
                    } else {
                        Text("其他设备上的这些日子会移到「最近删除」，保留 30 天。")
                    }
                }
        }
        if cloud.checkpointUnreadable {
            Button("重置同步状态", systemImage: "arrow.counterclockwise.icloud") { confirmCheckpointReset = true }
                .confirmationDialog("重置同步状态？", isPresented: $confirmCheckpointReset, titleVisibility: .visible) {
                    Button("重置并同步") {
                        do { try store.resetCloudSync() } catch { session.message = error.localizedDescription }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("本机日子不受影响。下次同步会与 iCloud 逐条重新比对，被替换的版本保留在「同步保留版本」。")
                }
        }
        if let date = cloud.lastSentAt {
            LabeledContent("最近发送") { Text(date, format: .dateTime.month().day().hour().minute()) }
        }
        if let date = cloud.lastFetchedAt {
            LabeledContent("最近接收") { Text(date, format: .dateTime.month().day().hour().minute()) }
        }
        Button {
            store.enableCloudSync()
            Task { await cloud.syncNow() }
        } label: {
            Label("同步", systemImage: "arrow.triangle.2.circlepath")
        }
        .disabled(cloud.isSyncing || store.loadError != nil || CloudSyncControl.isAutomated)
        if cloud.status == .accountChanged {
            Button("确认使用当前 iCloud 账户", systemImage: "person.crop.circle.badge.checkmark") {
                confirmAccountChange = true
            }
            .confirmationDialog("将本机日子同步到当前账户？", isPresented: $confirmAccountChange, titleVisibility: .visible) {
                Button("确认并同步") { Task { await cloud.confirmAccountChangeAndSync() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text("本机日子及照片将上传到系统当前登录的 iCloud 账户，请先确认账户归属。")
            }
        }
        if cloud.status == .zoneDeleted {
            Button("重新上传到 iCloud", systemImage: "icloud.and.arrow.up") {
                confirmReupload = true
            }
            .confirmationDialog("重新上传本机日子？", isPresented: $confirmReupload, titleVisibility: .visible) {
                Button("重新上传") { Task { await cloud.reuploadAfterZoneDeletion() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text("iCloud 中时光的资料已被删除。本机日子及照片会重新上传，并同步到你的其他设备。")
            }
        }
    }

    private func deleteCloudData() {
        guard session.activity.startDeletingCloudData() else { return }
        Task {
            defer { session.activity.finishDeletingCloudData() }
            do {
                try await CloudSyncControl.deleteCloudData(store: store, settings: settings)
                session.message = String(localized: "已删除同步到 iCloud 的数据，并关闭了这台设备的同步。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
            } catch { session.message = error.localizedDescription }
        }
    }

    private var backupSection: some View {
        Section {
            Button("导出备份", systemImage: "square.and.arrow.up") {
                prepareExport(name: String(localized: "时光备份", bundle: AppLocalization.bundle, locale: AppLocalization.locale), data: store.exportBackup)
            }
            .disabled(store.loadError != nil || session.activity.isBusy)
            Button("从文件恢复", systemImage: "square.and.arrow.down") { importing = true }
                .disabled(session.activity.isBusy)
                .confirmationDialog("恢复此备份？", isPresented: Binding(
                    get: { session.activity.pendingRestore != nil }, set: { if !$0 { session.activity.cancelRestore() } }
                ), titleVisibility: .visible, presenting: session.activity.pendingRestore) { _ in
                    Button("恢复备份", role: .destructive) {
                        guard let backup = session.activity.confirmRestore() else { return }
                        perform { try store.restoreBackup(backup) }
                    }
                    Button("取消", role: .cancel) { session.activity.cancelRestore() }
                } message: { backup in
                    Text("当前 \(store.days.count) 个日子将被备份中的 \(backup.days.count) 个日子替换。替换前会保留本机副本。开启同步时，更改也会同步到其他设备。")
                }
            if case .readingBackup = session.activity { ProgressView("正在读取备份") }
            if store.hasRecoveryBackup {
                Button("恢复上一次本机副本", systemImage: "arrow.uturn.backward") {
                    confirmRecovery = true
                }
                .confirmationDialog("恢复上一次本机副本？", isPresented: $confirmRecovery, titleVisibility: .visible) {
                    Button("恢复", role: .destructive) { perform { try store.restorePreviousBackup() } }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("将替换当前日子和分类。当前数据会留为新的本机副本。开启同步时，更改也会同步到其他设备。")
                }
            }
            // A library replaced while it couldn't be read is kept as raw data.
            if store.loadError == nil && store.hasUnreadableDataCopy {
                Button("导出替换前的原始数据", systemImage: "doc.badge.clock") {
                    prepareExport(name: String(localized: "时光替换前的原始数据", bundle: AppLocalization.bundle, locale: AppLocalization.locale), data: store.exportUnreadableDataCopy)
                }
                .disabled(session.activity.isBusy)
                Button("删除替换前的原始数据", systemImage: "trash", role: .destructive) {
                    confirmRawCopyDeletion = true
                }
                .confirmationDialog("删除替换前的原始数据？", isPresented: $confirmRawCopyDeletion, titleVisibility: .visible) {
                    Button("删除", role: .destructive) {
                        do { try store.deleteUnreadableDataCopy() }
                        catch { session.message = error.localizedDescription }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("这份数据包含恢复备份时被替换的日子和照片，删除后无法找回。")
                }
            }
            if store.hasMigrationBackup {
                Button("导出迁移前备份", systemImage: "externaldrive") {
                    prepareExport(name: String(localized: "时光迁移前备份", bundle: AppLocalization.bundle, locale: AppLocalization.locale), data: store.exportMigrationBackup)
                }
                .disabled(session.activity.isBusy)
            }
            if store.loadError == nil && store.hasInternalCopies {
                Button("清除本机内部副本", systemImage: "trash", role: .destructive) {
                    confirmInternalCleanup = true
                }
                .confirmationDialog("清除本机内部副本？", isPresented: $confirmInternalCleanup, titleVisibility: .visible) {
                    Button("清除", role: .destructive) {
                        do {
                            try store.clearInternalCopies()
                            session.message = String(localized: "本机内部副本已清除。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                        } catch { session.message = error.localizedDescription }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("将清理系统为安全回退留存的内部副本（含「上一次本机副本」、迁移前备份、替换前的原始数据与旧同步记录）及其占用的照片。当前的日子、「最近删除」与「同步保留版本」不受影响。清理后无法恢复，如有需要请先导出。")
                }
            }
        } header: {
            Text("备份与恢复")
                .font(Theme.sans(15, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .textCase(nil)
        } footer: {
            Text("备份包含全部日子、照片、分类，以及「最近删除」与「同步保留版本」。文件未加密，请妥善保管。恢复备份不会改变系统通知权限。「上一次本机副本」会一直保留，直到被下一次恢复或同步更新替换，或由你手动清除。")
        }
    }

    /// Dated on the device's clock; the ISO 8601 style alone would use UTC.
    static func filename(_ name: String, on date: Date, in zone: TimeZone = .autoupdatingCurrent) -> String {
        let day = Date.ISO8601FormatStyle(timeZone: zone).year().month().day().dateSeparator(.dash)
        return name + "-" + date.formatted(day)
    }

    private func prepareExport(name: String, data: () throws -> Data) {
        do {
            _ = session.activity.startExport(BackupDocument(data: try data()), filename: Self.filename(name, on: .now))
        } catch { session.message = error.localizedDescription }
    }

    /// A chosen backup is read off the main actor, then waits for the user to confirm its restore.
    private func readBackup(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error): session.message = error.localizedDescription
        case .success(let url):
            guard session.activity.startReading() else { return }
            Task {
                let read: Result<DayBackup, any Error>
                do { read = .success(try await DayBackup.load(from: url)) } catch { read = .failure(error) }
                do { try session.activity.finishReading(read) } catch { session.message = error.localizedDescription }
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            session.message = String(localized: "数据已恢复。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
        } catch { session.message = error.localizedDescription }
    }
}
