//
//  HomeMainView.swift
//  RockCrabCalendar
//
//  Created by YuSeongChoi on 11/26/25.
//

import SwiftUI
import RockCrabShared
import RockCrabDomain

struct HomeMainView: View {
    @State private var calendarVM: CalendarViewModel
    @State private var scheduleVM: QWERScheduleViewModel
    @State private var userVM: UserScheduleViewModel

    @State private var showCategorySheet: Bool = false
    @State private var isFabExpanded: Bool = false
    @State private var viewType: ViewType = .calendar
    @State private var navigationPath: [HomeRoute] = []
    @State private var searchText: String = ""
    @State private var isSearchExpanded: Bool = false
    @State private var selectedQWERDetail: QWERScheduleItem?
    @State private var favoriteScheduleIDs: Set<UUID>
    @State private var favoritesOnly = false

    private let scheduleRecordStore: ScheduleRecordStoreProtocol
    private let adRemovalManager: AdRemovalPurchaseManager
    private let interstitialAdService: InterstitialAdService
    private let userScheduleAdCounter: UserScheduleAdCounter
    private let userDefaults: UserDefaults
    private let onOpenNotificationSettings: () -> Void

    // Inject environment to build ViewModels with use-cases.
    init(environment: AppEnvironment = .live()) {
        let defaults = AppGroupUserDefaults.shared
        _favoriteScheduleIDs = State(initialValue: Self.loadFavorites(from: defaults))
        _calendarVM = State(initialValue: CalendarViewModel(
            holidayUseCase: environment.holidayUseCase,
            holidayStore: environment.holidayStore
        ))
        _scheduleVM = State(initialValue: QWERScheduleViewModel(
            useCase: environment.qwerScheduleUseCase,
            cacheStore: environment.scheduleCacheStore
        ))
        _userVM = State(initialValue: UserScheduleViewModel(
            useCase: environment.userScheduleUseCase,
            migrationStore: environment.userScheduleMigrationStore
        ))
        self.scheduleRecordStore = environment.scheduleRecordStore
        self.adRemovalManager = AdRemovalPurchaseManager()
        self.interstitialAdService = InterstitialAdService()
        self.userScheduleAdCounter = UserScheduleAdCounter()
        self.userDefaults = defaults
        self.onOpenNotificationSettings = {}
    }

    init(
        calendarVM: CalendarViewModel,
        scheduleVM: QWERScheduleViewModel,
        userVM: UserScheduleViewModel,
        scheduleRecordStore: ScheduleRecordStoreProtocol,
        adRemovalManager: AdRemovalPurchaseManager,
        interstitialAdService: InterstitialAdService,
        userScheduleAdCounter: UserScheduleAdCounter,
        userDefaults: UserDefaults = AppGroupUserDefaults.shared,
        onOpenNotificationSettings: @escaping () -> Void = {}
    ) {
        _favoriteScheduleIDs = State(initialValue: Self.loadFavorites(from: userDefaults))
        self.scheduleRecordStore = scheduleRecordStore
        self.adRemovalManager = adRemovalManager
        self.interstitialAdService = interstitialAdService
        self.userScheduleAdCounter = userScheduleAdCounter
        self.userDefaults = userDefaults
        self.onOpenNotificationSettings = onOpenNotificationSettings
        _calendarVM = State(initialValue: calendarVM)
        _scheduleVM = State(initialValue: scheduleVM)
        _userVM = State(initialValue: userVM)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                Color.appBackground
                    .ignoresSafeArea()

                VStack(spacing: 10) {
                    HomeDateSelectionView(
                        currentMonth: calendarVM.currentMonth,
                        onPrev: { calendarVM.changeMonth(by: -1) },
                        onNext: { calendarVM.changeMonth(by: 1) }
                    )
                    HomeCalendarOptionView(
                        viewType: viewType,
                        onShowFilter: {
                            AnalyticsHelper.logAction(
                                actionName: "home_filter_open",
                                label: "홈 필터 열기"
                            )
                            showCategorySheet = true
                        },
                        onToday: {
                            let today = Date()
                            calendarVM.select(date: today)
                            calendarVM.currentMonth = calendarVM.startOfMonth(for: today)
                            scheduleVM.selectedDate = today
                            AnalyticsHelper.logAction(
                                actionName: "home_today_tap",
                                label: "오늘 버튼 선택"
                            )
                        },
                        onSearch: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if viewType == .calendar {
                                    viewType = .list
                                    isSearchExpanded = true
                                } else {
                                    isSearchExpanded.toggle()
                                }
                            }

                            if !isSearchExpanded {
                                searchText = ""
                            }
                            AnalyticsHelper.logAction(
                                actionName: "schedule_search_toggle",
                                label: isSearchExpanded ? "검색 열기" : "검색 닫기",
                                parameters: [
                                    "view_type": viewType.analyticsLabel
                                ]
                            )
                        },
                        onToggleView: {
                            viewType = (viewType == .calendar) ? .list : .calendar
                            if viewType == .calendar {
                                isSearchExpanded = false
                                searchText = ""
                            }
                            AnalyticsHelper.logAction(
                                actionName: "home_view_type_change",
                                label: "홈 보기 방식 변경",
                                parameters: [
                                    "view_type": viewType.analyticsLabel
                                ]
                            )
                        },
                        isRefreshing: scheduleVM.isFetching,
                        onRefresh: {
                            Task { await scheduleVM.syncServerSchedules() }
                        }
                    )

                    if viewType == .list && isSearchExpanded {
                        HomeSearchBarView(text: $searchText)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    switch viewType {
                    case .calendar:
                        CalendarView(
                            calendarVM: calendarVM,
                            scheduleVM: scheduleVM,
                            userVM: userVM,
                            onEdit: { mode in
                                logScheduleEditOpen(mode)
                                navigationPath.append(.editSchedule(mode: mode))
                            },
                            onRecord: { target in
                                logRecordEditOpen(target)
                                navigationPath.append(.editRecord(target: target))
                            },
                            onDetails: { selectedQWERDetail = $0 }
                        )
                    case .list:
                        ScheduleListView(
                            calendarVM: calendarVM,
                            scheduleVM: scheduleVM,
                            userVM: userVM,
                            searchText: searchText,
                            onEdit: { mode in
                                logScheduleEditOpen(mode)
                                navigationPath.append(.editSchedule(mode: mode))
                            },
                            onRecord: { target in
                                logRecordEditOpen(target)
                                navigationPath.append(.editRecord(target: target))
                            },
                            onDetails: { selectedQWERDetail = $0 },
                            favorites: favoriteScheduleIDs,
                            favoritesOnly: $favoritesOnly
                        )
                    }
                }

                if isFabExpanded {
                    Color.black.opacity(0.001)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.2)) { isFabExpanded = false }
                        }
                }

                HomeScheduleFloatingButton(
                    isExpanded: $isFabExpanded,
                    onAddQWER: {
                        showCategorySheet = false
                        AnalyticsHelper.logAction(
                            actionName: "schedule_create_open",
                            label: "QWER 일정 추가 열기",
                            parameters: ["schedule_kind": "QWER"]
                        )
                        navigationPath.append(.addSchedule(kind: .qwer))
                    },
                    onAddUser: {
                        showCategorySheet = false
                        AnalyticsHelper.logAction(
                            actionName: "schedule_create_open",
                            label: "개인 일정 추가 열기",
                            parameters: ["schedule_kind": "개인"]
                        )
                        navigationPath.append(.addSchedule(kind: .user))
                    }
                )
            }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .addSchedule(let kind):
                    if kind == .user {
                        ScheduleEditView(
                            viewModel: ScheduleEditViewModel(
                                kind: .user,
                                defaultDate: scheduleVM.selectedDate,
                                qwerVM: scheduleVM,
                                userVM: userVM,
                                defaultColor: defaultUserScheduleColor
                            ),
                            adRemovalManager: adRemovalManager,
                            interstitialAdService: interstitialAdService,
                            userScheduleAdCounter: userScheduleAdCounter,
                            onOpenNotificationSettings: onOpenNotificationSettings
                        )
                    } else {
                        ScheduleEditView(
                            viewModel: ScheduleEditViewModel(
                                kind: .qwer,
                                defaultDate: scheduleVM.selectedDate,
                                qwerVM: scheduleVM,
                                userVM: userVM
                            ),
                            adRemovalManager: adRemovalManager,
                            interstitialAdService: interstitialAdService,
                            userScheduleAdCounter: userScheduleAdCounter,
                            onOpenNotificationSettings: onOpenNotificationSettings
                        )
                    }
                case .editSchedule(let mode):
                    ScheduleEditView(
                        viewModel: ScheduleEditViewModel(
                            mode: mode,
                            defaultDate: scheduleVM.selectedDate,
                            qwerVM: scheduleVM,
                            userVM: userVM
                        ),
                        adRemovalManager: adRemovalManager,
                        interstitialAdService: interstitialAdService,
                        userScheduleAdCounter: userScheduleAdCounter,
                        onOpenNotificationSettings: onOpenNotificationSettings
                    )
                case .editRecord(let target):
                    ScheduleRecordEditView(
                        viewModel: ScheduleRecordEditViewModel(
                            target: target,
                            store: scheduleRecordStore
                        ),
                        adRemovalManager: adRemovalManager,
                        interstitialAdService: interstitialAdService,
                        userScheduleAdCounter: userScheduleAdCounter
                    )
                }
            }
        }
        .toolbar(navigationPath.isEmpty ? .visible : .hidden, for: .tabBar)
        .sheet(item: $selectedQWERDetail) { item in
            qwerDetail(for: item)
        }
        .task {
            let year = Calendar.current.component(.year, from: Date())
            await calendarVM.fetchHolidayOnce(baseYear: year)
        }
        .task {
            await scheduleVM.syncOnFirstLaunchIfNeeded()
        }
        .onAppear {
            scheduleVM.selectedDate = calendarVM.selectedDate
            scheduleVM.loadCachedAndLocalSchedules()
            userVM.fetchAllSchedules()
            AnalyticsHelper.logScreen(
                screenName: "home",
                label: "홈 화면",
                parameters: [
                    "selected_view": viewType.analyticsLabel,
                    "qwer_schedule_count": scheduleVM.schedules.count,
                    "user_schedule_count": userVM.schedules.count
                ]
            )
        }
        .sheet(isPresented: $showCategorySheet) {
            CategoryFilterSheet(
                active: scheduleVM.activeCategories,
                onApply: { selected in
                    scheduleVM.setCategories(selected)
                    AnalyticsHelper.logAction(
                        actionName: "home_filter_apply",
                        label: "홈 필터 적용",
                        parameters: [
                            "selected_category_count": selected.count
                        ]
                    )
                }
            )
            .presentationDragIndicator(.visible)
            .presentationDetents([.fraction(0.7)])
        }
        .onChange(of: navigationPath) { _, newValue in
            if newValue.isEmpty {
                // 부분 갱신이 이미 반영되므로 캐시+로컬 동기화만 수행합니다.
                scheduleVM.loadCachedAndLocalSchedules()
                // userVM은 로컬 변경 시 바로 schedules에 반영되므로 fetch 생략 가능
            }
        }
        .onChange(of: viewType) { _, newValue in
            if newValue == .calendar {
                isSearchExpanded = false
                searchText = ""
            }
        }
    }

}

struct HomeScheduleHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: LocalizedStringKey
    let lastFetchedAt: Date?
    let didFailServerSync: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            if dynamicTypeSize.isAccessibilitySize {
                Text(title)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                syncStatus
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.headline)
                        .layoutPriority(1)
                    Spacer(minLength: 4)
                    syncStatus
                }
            }
            if didFailServerSync {
                Text("QWER 일정 갱신 실패")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.horizontal, 12)
    }

    private var syncStatus: some View {
        Group {
            if let lastFetchedAt {
                let formatter = AppDateFormatterFactory.dateTimeFormatter()
                let formattedDate = formatter.string(from: lastFetchedAt)
                Text(String.localizedStringWithFormat(
                    AppLocalization.string("QWER 갱신: %@"),
                    formattedDate
                ))
            } else {
                Text("QWER 갱신 전")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.trailing)
    }
}

private extension HomeMainView {
    static func loadFavorites(from defaults: UserDefaults) -> Set<UUID> {
        QWERFavoriteSchedules.load(from: defaults)
    }

    func toggleFavorite(_ id: UUID) {
        favoriteScheduleIDs = QWERFavoriteSchedules.toggle(id, in: favoriteScheduleIDs, store: userDefaults)
    }

    func qwerDetail(for item: QWERScheduleItem) -> some View {
        let venueZone = QWERScheduleClock.timeZone(for: item.place)
        let deviceZone = TimeZone.autoupdatingCurrent
        let isSaved = favoriteScheduleIDs.contains(item.id)
        return NavigationStack {
            List {
                Section {
                    Text(item.title).font(.headline)
                    Label(item.displayPlace, systemImage: "mappin")
                    if let start = item.startTime {
                        LabeledContent {
                            Text(formatDetailDate(start, zone: venueZone))
                        } label: {
                            if QWERScheduleClock.venueTimeZone(for: item.place) == nil {
                                Text("KST")
                            } else {
                                Text("현지 시각")
                            }
                        }
                        if venueZone.secondsFromGMT(for: start) != deviceZone.secondsFromGMT(for: start) {
                            LabeledContent("내 시간", value: formatDetailDate(start, zone: deviceZone))
                        }
                    } else {
                        Text(item.displayTime)
                    }
                }
                Button {
                    toggleFavorite(item.id)
                } label: {
                    if isSaved {
                        Label("관심 일정에서 제거", systemImage: "bookmark.fill")
                    } else {
                        Label("관심 일정에 저장", systemImage: "bookmark")
                    }
                }
                Button("편집") {
                    selectedQWERDetail = nil
                    logScheduleEditOpen(.editQWER(item))
                    navigationPath.append(.editSchedule(mode: .editQWER(item)))
                }
                ShareLink(item: QWERScheduleShareText.make(
                    for: item,
                    locale: AppLocalization.locale,
                    storeURL: RockCrabCalendarApp.appStoreURL
                )) {
                    Label("일정 공유", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("qwerScheduleShare")
            }
            .navigationTitle("일정 상세")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { selectedQWERDetail = nil }
                }
            }
        }
    }

    func formatDetailDate(_ date: Date, zone: TimeZone) -> String {
        let formatter = AppDateFormatterFactory.dateTimeFormatter()
        formatter.timeZone = zone
        return "\(formatter.string(from: date)) \(QWERScheduleClock.label(for: zone, at: date))"
    }
}

private extension HomeMainView {
    func logScheduleEditOpen(_ mode: ScheduleEditMode) {
        AnalyticsHelper.logAction(
            actionName: "schedule_edit_open",
            label: "일정 수정 열기",
            parameters: [
                "schedule_kind": mode.kind.analyticsLabel,
                "edit_mode": mode.analyticsModeLabel,
                "source_view": viewType.analyticsLabel
            ]
        )
    }

    func logRecordEditOpen(_ target: ScheduleRecordTarget) {
        AnalyticsHelper.logAction(
            actionName: "record_edit_open",
            label: "일정 기록 열기",
            parameters: [
                "schedule_kind": target.kind.analyticsLabel,
                "source_view": viewType.analyticsLabel
            ]
        )
    }

    var defaultUserScheduleColor: Color {
        if let colorHex = userDefaults.string(forKey: AppStorageKeys.lastUserScheduleColorHex),
           colorHex.isEmpty == false {
            return Color(hex: colorHex)
        }
        if let colorHex = userVM.schedules.last?.colorHex {
            return Color(hex: colorHex)
        }
        return .purple
    }
}

extension HomeMainView {
    private enum HomeRoute: Hashable {
        case addSchedule(kind: ScheduleEditKind)
        case editSchedule(mode: ScheduleEditMode)
        case editRecord(target: ScheduleRecordTarget)
    }

    enum ViewType {
        /// 달력
        case calendar
        /// 리스트
        case list

        var analyticsLabel: String {
            switch self {
            case .calendar:
                return "캘린더"
            case .list:
                return "리스트"
            }
        }
    }
}
