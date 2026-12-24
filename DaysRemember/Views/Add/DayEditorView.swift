import Accessibility
import SwiftUI

// Shared add/edit form. Changes remain local until Save.
struct DayEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DayStore.self) var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let editingDay: Day?
    /// The id a new day is saved with, which tells whoever opened the editor that it added it.
    private let newDayID: String
    @State private var draft: DayDraft
    @State private var coverPhoto = CoverPhotoPhase.idle
    @State private var showTemplateGallery = false
    @State private var showReminderSettings = false
    /// The date sheet's choice, which 完成 gives the draft.
    @State private var draftDate: Date
    @State private var showDatePicker = false
    @State private var confirmDiscard = false
    @State private var saveError: String?
    @FocusState private var titleFocused: Bool

    /// `date` and `categoryID` prefill a new day, e.g. from a calendar cell or a category's list.
    init(day: Day? = nil, date: Date? = nil, categoryID: String? = nil, newDayID: String = UUID().uuidString) {
        editingDay = day
        self.newDayID = newDayID
        let draft = DayDraft(editing: day, date: date ?? Today.date, categoryID: categoryID)
        _draft = State(initialValue: draft)
        _draftDate = State(initialValue: draft.date)
    }

    private var canSave: Bool { draft.canSave(isLoadingPhoto: coverPhoto.isLoading) }

    private var hasUnsavedChanges: Bool { coverPhoto.isLoading || draft.hasChanges }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DayEditorPreview(title: draft.title, date: draft.date, recurring: draft.recurring, solar: draft.solar,
                                 photo: draft.photo, photoData: draft.photoData,
                                 coverFocusX: $draft.coverFocusX, coverFocusY: $draft.coverFocusY, tint: previewTint)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                titleField.padding(.bottom, 12)
                DayEditorForm(selectedDate: draft.date, solar: $draft.solar, recurring: $draft.repeats,
                              reminderOffsets: draft.reminderOffsets, reminderTime: draft.reminderTime,
                              location: $draft.location,
                              onPickDate: {
                                  draftDate = draft.date
                                  showDatePicker = true
                              },
                              onEditReminders: { showReminderSettings = true })
                    .padding(.bottom, 22)

                SectionHeader(String(localized: "分类", bundle: AppLocalization.bundle, locale: AppLocalization.locale)).padding(.bottom, 10)
                DayEditorCategoryPills(categoryID: draft.categoryID, selectedCategory: draft.selectedCategory,
                                       storedName: draft.original.categoryDisplayName,
                                       onSelect: { draft.selectCategory($0) })
                    .padding(.bottom, 22)

                coverPicker.padding(.bottom, 28)

                SectionHeader(String(localized: "心情笔记", bundle: AppLocalization.bundle, locale: AppLocalization.locale)).padding(.bottom, 10)
                DayEditorNotes(note: $draft.note)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("dayEditorScroll")
        // The form passes under the bar, which softens it as a navigation bar would.
        .safeAreaBar(edge: .top, spacing: 0) {
            EditorNavBar(title: editingDay == nil
                             ? String(localized: "新的日子", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                             : String(localized: "编辑日子", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                         canSave: canSave, cancelIdentifier: "cancelDayButton", saveIdentifier: "saveDayButton",
                         onCancel: cancel, onSave: saveDay)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
        .interactiveDismissDisabled(hasUnsavedChanges)
        .onChange(of: store.categories, initial: true) { _, categories in
            // Remember a resolved selection so its later deletion cannot look like pending sync.
            if let category = categories.first(where: { $0.id == draft.categoryID }) {
                draft.selectedCategory = category
            }
        }
        // The keyboard would stay up behind a sheet.
        .onChange(of: showDatePicker || showTemplateGallery || showReminderSettings) { _, presenting in
            if presenting { titleFocused = false }
        }
        .sheet(isPresented: $showDatePicker) {
            DayEditorDatePickerSheet(solar: draft.solar, draftDate: $draftDate,
                                     onCancel: { showDatePicker = false }, onConfirm: confirmDraftDate)
        }
        .sheet(isPresented: $showTemplateGallery) {
            DayEditorTemplateGallery(photo: draft.photo, photoData: draft.photoData, tint: previewTint,
                                     onSelect: { preset in
                                         selectTemplate(preset)
                                         showTemplateGallery = false
                                     },
                                     onClose: { showTemplateGallery = false })
        }
        .sheet(isPresented: $showReminderSettings) {
            DayReminderSettingsView(offsets: draft.reminderOffsets, time: draft.reminderTime,
                                    globalOffsets: globalReminderOffsets, globalTime: globalReminderTime) { offsets, time in
                draft.reminderOffsets = offsets
                draft.reminderTime = time
            }
        }
        .alert("放弃未保存的修改？", isPresented: $confirmDiscard) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
        .alert("未能保存", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("好", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
        .sensoryFeedback(.selection, trigger: draft.photo)
        .sensoryFeedback(.selection, trigger: draft.reminderOffsets)
        .sensoryFeedback(.selection, trigger: draft.categoryID)
        .sensoryFeedback(.selection, trigger: draft.solar)
        .sensoryFeedback(.selection, trigger: draft.recurring)
        // The failure shows beside the photo button; VoiceOver hears it where it happens too.
        .onChange(of: coverPhoto == .failed) { _, failed in
            guard failed else { return }
            AccessibilityNotification.Announcement(Self.photoFailure).post()
        }
    }

    private static var photoFailure: String {
        String(localized: "照片未能加载，原封面已保留。请重新选择。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
    }

    // MARK: - Actions

    private func cancel() {
        if hasUnsavedChanges { confirmDiscard = true }
        else { dismiss() }
    }

    // MARK: - Cover preview

    private var previewTint: Color {
        store.categories.first(where: { $0.id == draft.categoryID })?.tint ?? Theme.bg2
    }

    /// The framing as VoiceOver reads it.
    static func framingDescription(x: Double, y: Double) -> String {
        String(localized: "水平 \(Int((x * 100).rounded()))%，垂直 \(Int((y * 100).rounded()))%",
               bundle: AppLocalization.bundle, locale: AppLocalization.locale)
    }

    // MARK: - Title

    private var titleField: some View {
        TextField("", text: $draft.title,
                  prompt: Text("给这一天起个名字").foregroundStyle(Theme.muted))
            .font(Theme.serif(20))
            .foregroundStyle(Theme.ink)
            .tint(Theme.accent)
            .submitLabel(.done)
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(Theme.card, in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline).allowsHitTesting(false) }
            .accessibilityLabel("日子名称")
            .accessibilityIdentifier("dayTitleField")
            .focused($titleFocused)
            // A new day starts with its name; the keyboard goes as the form scrolls. At accessibility
            // sizes the keyboard would cover nearly all of the form, so it waits for a tap.
            .onAppear {
                guard editingDay == nil, !dynamicTypeSize.isAccessibilitySize else { return }
                Task { @MainActor in titleFocused = true }
            }
    }

    // MARK: - Cover picker

    private var coverPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Button {
                    showTemplateGallery = true
                } label: {
                    Label("模板插图", systemImage: "square.grid.2x2")
                        .font(Theme.sans(16, weight: .semibold, relativeTo: .headline))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("openDayCoverTemplateGallery")

                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
                DayEditorPhotoButton(photo: draft.photo, photoData: draft.photoData,
                                     coverFocusX: draft.coverFocusX, coverFocusY: draft.coverFocusY, tint: previewTint,
                                     phase: $coverPhoto, onLoad: { draft.usePhoto($0) })
            }

            if coverPhoto == .failed {
                Label {
                    Text("照片未能加载，原封面已保留。请重新选择。")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.danger)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("dayCoverPhotoFailure")
            }

            DayEditorQuickTemplates(photo: draft.photo, photoData: draft.photoData, tint: previewTint,
                                    onSelect: selectTemplate)
        }
    }

    /// A template replaces a photo still loading, and the notice of one that failed.
    private func selectTemplate(_ preset: PhotoStyle) {
        coverPhoto = .idle
        draft.selectTemplate(preset)
    }

    // MARK: - Date picker sheet

    private func confirmDraftDate() {
        draft.date = draftDate
        showDatePicker = false
    }

    // MARK: - Save

    private var globalReminderTime: DayReminderTime {
        DayReminderTime(hour: store.settings?.notificationHour ?? 9,
                        minute: store.settings?.notificationMinute ?? 0)
    }

    private var globalReminderOffsets: [Int] {
        guard let settings = store.settings else { return [7, 3, 0] }
        var day = draft.original
        day.reminderOffsets = nil
        return NotificationManager.shared.offsets(for: day, settings: settings)
    }

    private func saveDay() {
        guard let draftDay = draft.day(id: editingDay?.id ?? newDayID, pinned: editingDay?.pinned ?? false) else {
            return
        }
        guard let new = DayDraft.applyingCategory(to: draftDay, selectedCategory: draft.selectedCategory,
                                                  categories: store.categories) else {
            saveError = String(localized: "所选分类已不可用，修改尚未保存。请选择其他分类后重试。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
            return
        }

        // The day may have synced while the editor was open; merge onto it rather than overwrite.
        let saved = editingDay.map { store.update(new, editedFrom: $0) } ?? store.add(new)
        guard saved else {
            saveError = store.loadError ?? store.saveError
                ?? String(localized: "这个日子已被删除，修改尚未保存。草稿已保留。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
            return
        }
        Haptics.success()
        dismiss()
        Task {
            #if DEBUG
            guard !DebugLaunch.isAutomated, !DebugLaunch.isUnitTesting else { return }
            #endif
            guard let settings = store.settings, let day = store.days.first(where: { $0.id == new.id }) else { return }
            let needsReminder = !NotificationManager.shared.offsets(for: day, settings: settings).isEmpty
            if needsReminder {
                _ = await NotificationManager.shared.requestAuthorization()
                store.rescheduleNotifications()
            }
        }
    }
}
