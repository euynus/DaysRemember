import SwiftUI

struct HomeView: View {
    @Environment(DayStore.self) var store
    @Environment(\.currentDay) private var today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(HomeLayout.preferenceKey) private var layout: HomeLayout = .postcard
    @State private var face: HomeFace = HomeFace.launchArgument ?? .upcoming
    /// Set once the feed has opened on the face its days call for; until then a change of face
    /// isn't the user's, so it makes no haptic.
    @State private var openedFace = HomeFace.launchArgument != nil
    @State private var cloud = CloudLibrarySync.shared
    @State private var heroPage: String?
    @State private var isSearching = false
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool
    @ScaledMetric(relativeTo: .title2) private var heroHeight: CGFloat = 204
    var onOpen: (Day) -> Void = { _ in }
    var onAdd: () -> Void = {}

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        let query = self.query
        let sorted = query.isEmpty ? store.sortedDays(store.days, today: today) : []
        let (upcoming, past) = Self.split(sorted, today: today)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if store.days.isEmpty {
                        emptyLibrary
                    } else if !query.isEmpty {
                        searchResults(query)
                    } else {
                        let days = face == .upcoming ? upcoming : past
                        if layout == .monthly && !days.isEmpty {
                            DayList(days: days, monthly: true, onOpen: onOpen)
                        } else if face == .upcoming {
                            UpcomingFace(days: upcoming, heroPage: $heroPage, heroHeight: heroHeight, onOpen: onOpen)
                        } else {
                            PastFace(days: past, heroHeight: heroHeight, onOpen: onOpen)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .id("home.feed.top")
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("home.feed")
            .scrollDismissesKeyboard(.interactively)
            // The feed passes under the header, which softens it as a navigation bar would.
            .safeAreaBar(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    header
                    if isSearching { searchField }
                    if !sorted.isEmpty {
                        HomeFacePicker(face: $face, layout: $layout, upcoming: upcoming.count, past: past.count)
                            .padding(.horizontal, 20)
                            .padding(.top, 4)
                            .padding(.bottom, 8)
                            .onAppear {
                                guard !openedFace else { return }
                                face = HomeFace.opening(upcoming: upcoming, past: past)
                                Task { @MainActor in openedFace = true }
                            }
                    }
                }
            }
            .onChange(of: face) {
                searchFocused = false
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    proxy.scrollTo("home.feed.top", anchor: .top)
                }
            }
            .onChange(of: layout) { proxy.scrollTo("home.feed.top", anchor: .top) }
            .onChange(of: searchText) { proxy.scrollTo("home.feed.top", anchor: .top) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
        .sensoryFeedback(.selection, trigger: face) { _, _ in openedFace }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "\(CNDate.short(today)) \(CNDate.weekday(today))", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                    .font(Theme.sans(17, weight: .semibold, relativeTo: .headline))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                MetaRow(metaItems)
            }
            Spacer(minLength: 8)
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    isSearching.toggle()
                    if !isSearching { searchText = ""; searchFocused = false }
                }
            } label: {
                Image(systemName: isSearching ? "xmark" : "magnifyingglass")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(isSearching
                ? String(localized: "关闭搜索", bundle: AppLocalization.bundle, locale: AppLocalization.locale)
                : String(localized: "搜索日子", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
            .accessibilityIdentifier("home.search")
            FAB(systemName: "plus", size: 36, dark: true, action: onAdd)
                .accessibilityLabel("添加日子")
                .accessibilityIdentifier("home.addDay")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Lunar day and solar term below the date.
    private var metaItems: [MetaItem] {
        var items: [MetaItem] = [MetaItem(text: Lunar.fmt(today), color: Theme.muted)]
        if let term = SolarTerms.name(for: today) {
            items.append(MetaItem(text: term, color: Theme.accent, bold: true))
        }
        return items
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.muted)
            TextField("搜索标题、地点、备注、分类", text: $searchText)
                .font(Theme.sans(15, weight: .medium))
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { searchFocused = false }
                .accessibilityLabel("搜索日子")
                .accessibilityIdentifier("home.searchField")
            if !searchText.isEmpty {
                Button("清除", systemImage: "xmark.circle.fill") { searchText = "" }
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .foregroundStyle(Theme.muted)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home.clearSearch")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(Theme.card, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        // Focus as soon as the field is inserted, one runloop later so the responder chain
        // has the field: opening search stays a single tap.
        .onAppear { Task { @MainActor in searchFocused = true } }
    }

    // MARK: Feed

    /// Splits the sorted feed into 将至 and 已过, computing each day once.
    private static func split(_ days: [Day], today: Date) -> (upcoming: [Day], past: [Day]) {
        var upcoming: [Day] = []
        var past: [Day] = []
        for day in days {
            if DayInfo.compute(day, today: today).isPast { past.append(day) } else { upcoming.append(day) }
        }
        return (upcoming, past)
    }

    // MARK: Empty and search

    private var emptyLibrary: some View {
        VStack(spacing: 12) {
            if cloud.isFirstDownloadPending {
                ContentUnavailableView {
                    Label(String(localized: "正在从 iCloud 同步", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                          systemImage: "icloud.and.arrow.down")
                } description: {
                    Text(String(localized: "你在其他设备上记录的日子即将呈现。", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
                } actions: {
                    ProgressView()
                }
                .foregroundStyle(Theme.muted)
            } else {
                ContentUnavailableView(String(localized: "这里还没有日子", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                                       systemImage: "calendar.badge.plus",
                                       description: Text(String(localized: "记下值得期盼或回望的一天，让时光替你珍藏。", bundle: AppLocalization.bundle, locale: AppLocalization.locale)))
                    .foregroundStyle(Theme.muted)
            }
            Button("记录第一个日子", systemImage: "plus", action: onAdd)
                .buttonStyle(.borderedProminent)
                .tint(Theme.ink)
        }
        .padding(.top, 56)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func searchResults(_ query: String) -> some View {
        let matched = store.days(matching: query, today: today)
        if matched.isEmpty {
            FeedEmptyState(title: String(localized: "没有找到日子", bundle: AppLocalization.bundle, locale: AppLocalization.locale),
                           symbol: "magnifyingglass",
                           detail: String(localized: "换个关键词试试。", bundle: AppLocalization.bundle, locale: AppLocalization.locale))
        } else {
            DayList(days: matched, onOpen: onOpen)
        }
    }
}
