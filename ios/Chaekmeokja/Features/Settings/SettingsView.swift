import APIClient
import DesignSystem
import SwiftUI

/// 설정(S17). 모양은 `v2-Settings` 보드. 서재 탭 경로에 쌓이고 탭 바는 남긴다(IOS-23).
struct SettingsView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: SettingsModel?

    var body: some View {
        Group {
            if let model {
                SettingsContent(model: model)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(String(localized: .settingsTitle))
        // 서재에서 푸시로 연다(IOS-23). 큰 제목이면 밀려 들어오는 동안 서재의 맞춤 큰 제목(책 그림 + "서재")과
        // 같은 자리에 겹쳐 그려진다(QA10-01). 다른 푸시 화면처럼 작은 제목(IOS-28).
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let model = self.model ?? appModel.makeSettingsModel()
            self.model = model
            await model.load()
        }
        .onDisappear {
            if let model { Task { await model.closeTimePicker() } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let model {
                Task { await model.sceneBecameActive() }
            }
        }
    }
}

private struct SettingsContent: View {
    let model: SettingsModel
    @Environment(\.openHighlight) private var openRoute
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    var body: some View {
        switch model.phase {
        case .failed, .notFound:
            ContentUnavailableView {
                Label(String(localized: .settingsLoadFailedTitle), systemImage: "exclamationmark.triangle")
            } description: {
                Text(.settingsLoadFailedBody)
            } actions: {
                Button(String(localized: .settingsRetry)) { Task { await model.retry() } }
                    .dsPrimary()
            }
        case .loading:
            form.redacted(reason: .placeholder).disabled(true)
        case .loaded:
            form
        }
    }

    /// 토글 값은 모델이 갖고, 바꾸면 모델에 보낸다.
    private func binding(_ value: Bool, set: @escaping @MainActor (Bool) async -> Void) -> Binding<Bool> {
        Binding(get: { value }, set: { newValue in Task { await set(newValue) } })
    }

    private var form: some View {
        List {
            if model.showsPermissionBanner {
                Section {
                    VStack(alignment: .leading, spacing: DSSpacing.s2) {
                        Label(SettingsModel.permissionBannerText, systemImage: "bell.slash")
                        Button(String(localized: .settingsOpenSystemSettings)) { model.openNotificationSettings() }
                            .dsText()
                    }
                    .padding(.vertical, DSSpacing.s1)
                }
            }
            Section {
                LabeledContent(String(localized: .settingsReminderToggle)) {
                    Toggle(
                        String(localized: .settingsReminderToggle),
                        isOn: binding(model.reviewEnabled) { await model.setReviewEnabled($0) }
                    )
                    .labelsHidden()
                }
                Button {
                    if model.isTimePickerOpen {
                        Task { await model.closeTimePicker() }
                    } else {
                        model.openTimePicker()
                    }
                } label: {
                    LabeledContent(String(localized: .settingsReviewTime), value: model.reviewTimeText)
                }
                .foregroundStyle(model.isTimeRowEnabled ? .primary : .secondary)
                .disabled(!model.isTimeRowEnabled)
                if model.isTimePickerOpen {
                    ReviewTimePicker(model: model)
                }
                LabeledContent(String(localized: .settingsHidePreview)) {
                    Toggle(
                        String(localized: .settingsHidePreview),
                        isOn: binding(model.hidePreview) { await model.setHidePreview($0) }
                    )
                    .labelsHidden()
                }
            } header: {
                Text(.settingsReminderHeader)
            } footer: {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    if model.isTimePickerOpen {
                        Text(model.timeStepText)
                    }
                    Text(.settingsHidePreviewFooter)
                }
            }
            // 토글은 시스템 초록이 아닌 강조색(QA10-08).
            // 목록 전체에 걸면 로그아웃 확인 같은 알림 버튼까지 물든다(QA13-20).
            .tint(DSColor.brand)

            Section(String(localized: .settingsAccount)) {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(model.providerText)
                    if let email = model.emailMasked {
                        Text(email).font(.subheadline).foregroundStyle(DSColor.inkSecondary)
                    }
                }
                Button(String(localized: .settingsLogout)) { model.requestLogout() }
                    .foregroundStyle(DSColor.ink)
                    .alert(
                        String(localized: .settingsLogoutConfirmTitle),
                        isPresented: Binding(
                            get: { model.isLogoutConfirmPresented },
                            set: { if !$0 { model.cancelLogout() } }
                        )
                    ) {
                        Button(String(localized: .settingsCancel), role: .cancel) { model.cancelLogout() }
                        Button(String(localized: .settingsLogout), role: .destructive) {
                            Task { await model.confirmLogout() }
                        }
                    } message: {
                        Text(.settingsLogoutFooter)
                    }
            }

            // 머리글은 모두 기본 모양으로 둔다. 글자색은 줄에만 준다(QA1-07).
            Section(String(localized: .settingsHelp)) {
                Group {
                    // 앱 밖으로 나가는 줄은 바깥 화살표, 안으로 들어가는 줄은 꺾쇠(QA6-08).
                    externalRow(String(localized: .settingsTerms)) { model.openTerms() }
                    externalRow(String(localized: .settingsPrivacy)) { model.openPrivacy() }
                    externalRow(String(localized: .settingsSupport)) { model.openSupport() }
                    // 문장 글꼴(본명조)의 SIL OFL 1.1 고지(QA4-11).
                    NavigationLink(String(localized: .settingsOpenSourceLicenses)) { OpenSourceLicensesView() }
                }
                .foregroundStyle(DSColor.ink)
            }

            // 계정 삭제는 표준 줄 하나. 버전은 줄이 아닌 바닥글로 둔다(QA1-08).
            Section {
                Button(String(localized: .settingsDeleteAccount), role: .destructive) { openRoute(.accountDelete) }
                    .frame(maxWidth: .infinity)
            } footer: {
                Text(model.versionText)
                    .frame(maxWidth: .infinity)
            }
        }
        .listStyle(.insetGrouped)
        // 버전 줄이 탭 바에 가리지 않게 목록 끝에 여백을 둔다(QA13-23).
        .contentMargins(.bottom, DSSpacing.s8, for: .scrollContent)
        .alert(
            String(localized: .settingsLogoutBlockedTitle),
            isPresented: Binding(
                get: { model.logoutBlockedCount != nil },
                set: { if !$0 { model.dismissLogoutBlocked() } }
            )
        ) {
            Button(String(localized: .settingsDismiss)) { model.dismissLogoutBlocked() }
        } message: {
            Text(model.logoutBlockedMessage)
        }
        .safeAreaInset(edge: .bottom) {
            if let banner = model.banner {
                DSToast(banner)
                    .onTapGesture { model.dismissBanner() }
                    .task(id: banner) {
                        // VoiceOver로 읽어 주고, VoiceOver가 켜져 있으면 저절로 닫지 않는다(H-16).
                        AccessibilityNotification.Announcement(banner).post()
                        guard !voiceOverEnabled else { return }
                        try? await Task.sleep(for: .seconds(4))
                        model.dismissBanner()
                    }
            }
        }
    }
}

extension SettingsContent {
    /// 앱 밖(브라우저, 메일)으로 여는 줄. 오른쪽에 바깥 화살표.
    fileprivate func externalRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.inkTertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
    }
}
