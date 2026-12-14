//
//  SettingsView.swift
//  RockCrabCalendar
//
//  Created by YuSeongChoi on 2026/01/15.
//

import SwiftUI
import UIKit
import RockCrabShared

struct SettingsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppStorageKeys.preferredAppLanguage, store: AppGroupUserDefaults.shared)
    private var preferredAppLanguageRaw = AppLanguageOption.system.rawValue
    @State private var scheduleVM: QWERScheduleViewModel
    @State private var userVM: UserScheduleViewModel
    @State private var adRemovalManager: AdRemovalPurchaseManager

    @State private var isExporting = false
    @State private var isSyncingServer = false
    @State private var isClearingFetched = false
    @State private var exportURL: URL? = nil
    @State private var showShareSheet = false
    @State private var showExportError = false
    @State private var exportErrorMessage = ""
    @State private var showSyncResult = false
    @State private var syncResultMessage = ""
    @State private var showClearConfirmAlert = false
    @State private var showPurchaseResult = false
    @State private var purchaseResultMessage = ""
    @State private var notificationAuthorizationStatus: NotificationAuthorizationStatus = .notDetermined

    init(
        scheduleVM: QWERScheduleViewModel,
        userVM: UserScheduleViewModel,
        adRemovalManager: AdRemovalPurchaseManager
    ) {
        _scheduleVM = State(initialValue: scheduleVM)
        _userVM = State(initialValue: userVM)
        _adRemovalManager = State(initialValue: adRemovalManager)
    }

    var body: some View {
        ZStack {
            Color.appBackground
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("QWER 서버 일정")
                            .font(.headline)

                        actionButton(
                            title: "서버에 저장된 스케줄 가져오기",
                            isLoading: isSyncingServer || scheduleVM.isFetching,
                            isDisabled: isSyncingServer || isClearingFetched || scheduleVM.isFetching,
                            action: syncServerSchedules
                        )

                        actionButton(
                            title: "가져온 스케줄 삭제하기",
                            isLoading: isClearingFetched,
                            isDisabled: isSyncingServer || isClearingFetched || scheduleVM.isFetching,
                            action: { showClearConfirmAlert = true }
                        )

                        if let lastFetchedAt = scheduleVM.lastFetchedAt {
                            Text(String.localizedStringWithFormat(
                                AppLocalization.string("마지막 가져오기: %@"),
                                formatDateTime(lastFetchedAt)
                            ))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("아직 서버에서 가져온 스케줄이 없습니다.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(Color.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("일정")
                            .font(.headline)

                        actionButton(
                            title: "전체 일정 내보내기 (ICS)",
                            isLoading: isExporting,
                            isDisabled: isExporting,
                            action: exportSchedules
                        )
                    }
                    .padding(16)
                    .background(Color.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("알림")
                            .font(.headline)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                Image(systemName: notificationAuthorizationStatus.isAuthorized ? "bell.badge.fill" : "bell.slash.fill")
                                    .foregroundStyle(notificationAuthorizationStatus.isAuthorized ? Color.green : Color.orange)
                                Text(notificationAuthorizationStatus.summaryText)
                                    .fontWeight(.semibold)
                            }
                            Text(notificationAuthorizationStatus.detailText)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(UIColor.secondarySystemFill))
                        )

                        if notificationAuthorizationStatus.isAuthorized == false {
                            actionButton(
                                title: notificationSettingsButtonTitle,
                                isLoading: false,
                                isDisabled: false,
                                action: handleNotificationSettingsTap
                            )
                        }
                    }
                    .padding(16)
                    .background(Color.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("광고")
                            .font(.headline)

                        if adRemovalManager.isAdsRemoved {
                            HStack(spacing: 10) {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundStyle(Color.green)
                                Text("광고 제거가 적용되어 있습니다.")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(UIColor.secondarySystemFill))
                            )
                        } else {
                            actionButton(
                                title: removeAdsButtonTitle,
                                isLoading: adRemovalManager.isPurchaseActionRunning,
                                isDisabled: adRemovalManager.isPurchaseActionRunning,
                                action: purchaseRemoveAds
                            )
                        }

                        actionButton(
                            title: "구매 복원",
                            isLoading: adRemovalManager.isRestoring,
                            isDisabled: adRemovalManager.isPurchaseActionRunning,
                            action: restorePurchases
                        )

                        #if DEBUG
                        if !adRemovalManager.isAdsRemoved {
                            actionButton(
                                title: "광고 제거 로컬 적용",
                                isLoading: false,
                                isDisabled: adRemovalManager.isPurchaseActionRunning,
                                action: applyDebugAdRemoval
                            )
                        }
                        if adRemovalManager.isAdsRemoved {
                            actionButton(
                                title: "광고 제거 로컬 해제",
                                isLoading: false,
                                isDisabled: adRemovalManager.isPurchaseActionRunning,
                                action: resetDebugAdRemoval
                            )
                        }
                        #endif
                    }
                    .padding(16)
                    .background(Color.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("앱 언어")
                            .font(.headline)

                        Menu {
                            Picker("앱 언어", selection: $preferredAppLanguageRaw) {
                                ForEach(AppLanguageOption.allCases) { option in
                                    Text(option.displayName)
                                        .tag(option.rawValue)
                                }
                            }
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(selectedLanguage.displayName)
                                        .fontWeight(.semibold)
                                    Text("앱과 위젯에 사용할 언어를 선택합니다.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(UIColor.secondarySystemFill))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color(UIColor.separator).opacity(0.35), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(Color.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .foregroundStyle(Color.textColor)
        .navigationTitle("설정")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showShareSheet) {
            if let url = exportURL {
                ActivityView(activityItems: [url])
            }
        }
        .alert("내보내기 실패", isPresented: $showExportError) {
            Button("확인", role: .cancel) { }
        } message: {
            Text(exportErrorMessage)
        }
        .alert("서버 일정 동기화", isPresented: $showSyncResult) {
            Button("확인", role: .cancel) { }
        } message: {
            Text(syncResultMessage)
        }
        .alert("가져온 스케줄을 삭제할까요?", isPresented: $showClearConfirmAlert) {
            Button("삭제", role: .destructive) {
                clearFetchedServerSchedules()
            }
            Button("취소", role: .cancel) { }
        } message: {
            Text("서버의 원본 데이터는 삭제되지 않습니다. 앱에 저장된 가져온 일정만 삭제합니다.")
        }
        .alert("광고 제거", isPresented: $showPurchaseResult) {
            Button("확인", role: .cancel) { }
        } message: {
            Text(purchaseResultMessage)
        }
        .task {
            await adRemovalManager.refresh()
            await refreshNotificationAuthorizationStatus()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task { @MainActor in
                await refreshNotificationAuthorizationStatus()
            }
        }
    }

    private func exportSchedules() {
        isExporting = true

        Task { @MainActor in
            let qwer = scheduleVM.schedules
            let user = userVM.schedules
            let ics = ICSExporter.makeCalendar(
                qwerSchedules: qwer,
                userSchedules: user
            )
            let filename = "RockCrabCalendar.ics"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)

            do {
                try ics.write(to: url, atomically: true, encoding: .utf8)
                exportURL = url
                showShareSheet = true
            } catch {
                exportErrorMessage = error.localizedDescription
                showExportError = true
            }

            isExporting = false
        }
    }

    private func syncServerSchedules() {
        isSyncingServer = true

        Task { @MainActor in
            let success = await scheduleVM.syncServerSchedules()
            isSyncingServer = false
            syncResultMessage = success
                ? AppLocalization.string("서버에서 최신 QWER 일정을 가져왔습니다.")
                : AppLocalization.string("서버 일정 가져오기에 실패했습니다. 네트워크 상태를 확인해 주세요.")
            showSyncResult = true
        }
    }

    private func clearFetchedServerSchedules() {
        isClearingFetched = true

        Task { @MainActor in
            await scheduleVM.clearFetchedServerSchedules()
            isClearingFetched = false
            syncResultMessage = AppLocalization.string("가져온 서버 일정을 삭제했습니다. 로컬로 추가한 일정은 유지됩니다.")
            showSyncResult = true
        }
    }

    private func purchaseRemoveAds() {
        Task { @MainActor in
            await adRemovalManager.purchase()
            updatePurchaseResultMessage()
        }
    }

    private func restorePurchases() {
        Task { @MainActor in
            await adRemovalManager.restorePurchases()
            updatePurchaseResultMessage()
        }
    }

    #if DEBUG
    private func applyDebugAdRemoval() {
        adRemovalManager.applyDebugPurchase()
        purchaseResultMessage = AppLocalization.string("광고 제거 로컬 테스트가 적용되었습니다.")
        showPurchaseResult = true
    }

    private func resetDebugAdRemoval() {
        adRemovalManager.resetDebugPurchase()
        purchaseResultMessage = AppLocalization.string("광고 제거 로컬 테스트가 해제되었습니다.")
        showPurchaseResult = true
    }
    #endif

    private func updatePurchaseResultMessage() {
        switch adRemovalManager.state {
        case .purchased:
            purchaseResultMessage = AppLocalization.string("광고 제거가 적용되었습니다.")
        case .cancelled:
            purchaseResultMessage = AppLocalization.string("구매가 취소되었습니다.")
        case .pending:
            purchaseResultMessage = AppLocalization.string("구매 승인 대기 중입니다. 승인 완료 후 광고 제거가 적용됩니다.")
        case .failed(let message):
            purchaseResultMessage = message
        default:
            purchaseResultMessage = adRemovalManager.isAdsRemoved
                ? AppLocalization.string("광고 제거가 적용되었습니다.")
                : AppLocalization.string("복원할 구매 내역이 없습니다.")
        }
        showPurchaseResult = true
    }

    private func refreshNotificationAuthorizationStatus() async {
        notificationAuthorizationStatus = await NotificationManager.shared.authorizationStatus()
    }

    private func handleNotificationSettingsTap() {
        Task { @MainActor in
            switch notificationAuthorizationStatus {
            case .notDetermined:
                _ = await NotificationManager.shared.requestAuthorization()
                await refreshNotificationAuthorizationStatus()
            case .denied:
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                await UIApplication.shared.open(url)
            case .authorized:
                break
            }
        }
    }

    private func formatDateTime(_ date: Date) -> String {
        return AppDateFormatterFactory.dateTimeFormatter().string(from: date)
    }

    private var selectedLanguage: AppLanguageOption {
        AppLanguageOption(rawValue: preferredAppLanguageRaw) ?? .system
    }

    private var removeAdsButtonTitle: String {
        #if DEBUG
        return "광고 제거 구매 테스트 \(adRemovalManager.displayPrice)"
        #else
        return "광고 제거 구매 \(adRemovalManager.displayPrice)"
        #endif
    }

    private var notificationSettingsButtonTitle: String {
        switch notificationAuthorizationStatus {
        case .notDetermined:
            return AppLocalization.string("알림 켜기")
        case .denied:
            return AppLocalization.string("기기 알림 설정 열기")
        case .authorized:
            return ""
        }
    }

    @ViewBuilder
    private func actionButton(
        title: String,
        isLoading: Bool,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(LocalizedStringKey(title))
                    .fontWeight(.semibold)
                Spacer()
                if isLoading {
                    ProgressView()
                        .tint(Color.textColor)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(UIColor.secondarySystemFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color(UIColor.separator).opacity(0.35), lineWidth: 1)
            )
            .foregroundStyle(Color.textColor)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

private extension AdRemovalPurchaseManager {
    var isPurchaseActionRunning: Bool {
        switch state {
        case .loading, .purchasing, .restoring:
            return true
        case .idle, .purchased, .cancelled, .pending, .failed:
            return false
        }
    }

    var isRestoring: Bool {
        if case .restoring = state {
            return true
        }
        return false
    }
}
