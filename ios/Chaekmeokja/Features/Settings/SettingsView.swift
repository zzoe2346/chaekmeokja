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
                DSLoadingState()
            }
        }
        // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 다른 화면으로 가는 것이 아니라 같은 화면 안 단계다(SEO-209).
        .dsPhaseTransition(model?.phase)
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
            LoadFailedState(title: String(localized: .settingsLoadFailedTitle)) { Task { await model.retry() } }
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
                        // 본문 동작은 캡슐(SEO-228).
                        Button(String(localized: .settingsOpenSystemSettings), systemImage: "gearshape") {
                            model.openNotificationSettings()
                        }
                        .dsCapsule()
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
                // 꺼졌을 때는 시스템 secondaryLabel과 같은 ink-tertiary.
                .foregroundStyle(model.isTimeRowEnabled ? DSColor.ink : DSColor.inkTertiary)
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
                        Text(email).dsTextStyle(.body).foregroundStyle(DSColor.inkSecondary)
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
                    // 네 줄 모두 앱 안에서 열리니 끝은 꺾쇠 하나로 같다(SEO-179). 앞 둘은 앱 안 시트로 연다(SEO-177).
                    sheetRow(String(localized: .settingsTerms)) { model.openTerms() }
                    sheetRow(String(localized: .settingsPrivacy)) { model.openPrivacy() }
                    // 앱 안 메일 작성 창, 메일 계정이 없으면 주소 알림(SEO-153).
                    Button {
                        model.contactDeveloper()
                    } label: {
                        DSNavRow {
                            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                Text(.settingsContact)
                                Text(.settingsContactCaption)
                                    .dsTextStyle(.note)
                                    .foregroundStyle(DSColor.inkSecondary)
                            }
                        }
                    }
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
        .dsListBackground()
        .listStyle(.insetGrouped)
        .sheet(
            isPresented: Binding(
                get: { model.isMailComposePresented },
                set: { if !$0 { model.dismissMailCompose() } }
            )
        ) {
            MailComposeView(draft: model.contactMail) { model.dismissMailCompose() }
                .ignoresSafeArea()
        }
        .alert(
            String(localized: .settingsContactNoMailTitle),
            isPresented: Binding(
                get: { model.isNoMailAlertPresented },
                set: { if !$0 { model.dismissNoMailAlert() } }
            )
        ) {
            Button(String(localized: .settingsContactCopy)) { model.copyContactAddress() }
            Button(String(localized: .settingsDismiss), role: .cancel) { model.dismissNoMailAlert() }
        } message: {
            Text(.settingsContactNoMailMessage(model.contactAddress))
        }
        // 버전 줄이 탭 바에 가리지 않게 목록 끝에 여백을 둔다(QA13-23).
        .contentMargins(.bottom, DSSpacing.s8, for: .scrollContent)
        .alert(
            String(localized: .agreementUploadingTitle),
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
                    .transition(DSTransition.rise)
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
        // 실패 띠가 아래에서 올라오고 내려간다.
        .dsAnimation(value: model.banner)
    }
}

extension SettingsContent {
    /// 앱 안 시트로 문서를 여는 줄. 꺾쇠는 옆 `NavigationLink` 줄과 같은 `DSNavRow` 꺾쇠.
    fileprivate func sheetRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DSNavRow { Text(title) }
        }
    }
}
