import SwiftUI

struct RecentlyDeletedView: View {
    @Environment(DayStore.self) private var store
    @State private var deletion: DeletedDay?
    @State private var failedDeletion: DeletedDay?

    var body: some View {
        List {
            if store.deletedDays.isEmpty {
                ContentUnavailableView("没有最近删除的日子", systemImage: "trash")
                    .listRowBackground(Color.clear)
            }
            ForEach(store.deletedDays) { entry in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.day.title).font(Theme.serif(17)).foregroundStyle(Theme.ink)
                        Text(entry.deletedAt, format: .dateTime.year().month().day())
                            .font(Theme.sans(12)).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    Button { store.restoreDeletedDay(id: entry.id) } label: {
                        Label("恢复", systemImage: "arrow.uturn.backward")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("恢复\(entry.day.title)")
                    .buttonStyle(.borderless)
                    Button(role: .destructive) { deletion = entry } label: {
                        Label("永久删除", systemImage: "trash")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("永久删除\(entry.day.title)")
                    .buttonStyle(.borderless)
                }
                .listRowBackground(Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("最近删除")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("永久删除这个日子？", isPresented: Binding(
            get: { deletion != nil }, set: { if !$0 { deletion = nil } }
        ), titleVisibility: .visible, presenting: deletion) { entry in
            Button("永久删除", role: .destructive) {
                if !store.permanentlyDeleteDay(id: entry.id, confirming: entry) { failedDeletion = entry }
            }
            Button("取消", role: .cancel) { deletion = nil }
        } message: { _ in
            Text("这个日子和它的照片会从最近删除、同步保留版本、上一次本机副本和迁移前备份中删除，无法找回。已导出的备份文件不受影响。")
        }
        .alert("操作失败", isPresented: Binding(
            get: { failedDeletion != nil }, set: { if !$0 { failedDeletion = nil } }
        ), presenting: failedDeletion) { entry in
            Button("重试") { deletion = entry }
            Button("好", role: .cancel) {}
        } message: { _ in Text(store.loadError ?? store.saveError ?? "") }
    }
}
