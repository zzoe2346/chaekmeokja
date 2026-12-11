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
        // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 다른 화면으로 가는 것이 아니라 같은 화면 안 단계다.
        .dsPhaseTransition(model?.phase)
        .navigationTitle(String(localized: .settingsTitle))
        // 서재에서 푸시로 연다(IOS-23). 큰 제목이면 밀려 들어오는 동안 서재의 맞춤 큰 제목(책 그림 + "서재")과
        // 같은 자리에 겹쳐 그려진다. 다른 푸시 화면처럼 작은 제목(IOS-28).
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let model = self.model ?? appModel.makeSettingsModel()
            self.model = model
            await model.load()
        }
        .onDisappear {
            if let model { Task { await model.closeTimePicker() } }
        }
        // 게스트가 계정 카드에서 Apple로 로그인하면 계정 카드를 다시 그린다.
        .onChange(of: appModel.isGuest) { _, isGuest in
            if !isGuest, let model { Task { await model.load() } }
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
            accountCard
            if model.showsPermissionBanner {
                Section {
                    VStack(alignment: .leading, spacing: DSSpacing.s2) {
                        Label(SettingsModel.permissionBannerText, systemImage: "bell.slash")
                        // 본문 동작은 캡슐.
                        Button(String(localized: .settingsOpenSystemSettings), systemImage: "gearshape") {
                            model.openNotificationSettings()
                        }
                        .dsCapsule()
                    }
                    .padding(.vertical, DSSpacing.s1)
                }
            }
            Section {
                LabeledContent {
                    Toggle(
                        String(localized: .settingsReminderToggle),
                        isOn: binding(model.reviewEnabled) { await model.setReviewEnabled($0) }
                    )
                    .labelsHidden()
                } label: {
                    TileLabel(symbol: "bell.fill", tint: BookCoverPalette.color(at: 0)) {
                        Text(.settingsReminderToggle)
                    }
                }
                Button {
                    if model.isTimePickerOpen {
                        Task { await model.closeTimePicker() }
                    } else {
                        model.openTimePicker()
                    }
                } label: {
                    LabeledContent {
                        Text(model.reviewTimeText)
                    } label: {
                        TileLabel(symbol: "clock.fill", tint: BookCoverPalette.color(at: 5)) {
                            Text(.settingsReviewTime)
                        }
                    }
                }
                // 꺼졌을 때는 시스템 secondaryLabel과 같은 ink-tertiary.
                .foregroundStyle(model.isTimeRowEnabled ? DSColor.ink : DSColor.inkTertiary)
                .disabled(!model.isTimeRowEnabled)
                if model.isTimePickerOpen {
                    ReviewTimePicker(model: model)
                }
                LabeledContent {
                    Toggle(
                        String(localized: .settingsHidePreview),
                        isOn: binding(model.hidePreview) { await model.setHidePreview($0) }
                    )
                    .labelsHidden()
                } label: {
                    TileLabel(symbol: "eye.slash.fill", tint: DSColor.inkTertiary) {
                        Text(.settingsHidePreview)
                    }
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
            // 토글은 시스템 초록이 아닌 강조색.
            // 목록 전체에 걸면 로그아웃 확인 같은 알림 버튼까지 물든다.
            .tint(DSColor.brand)

            // 머리글은 모두 기본 모양으로 둔다. 글자색은 줄에만 준다.
            Section(String(localized: .settingsHelp)) {
                Group {
                    // 모두 앱 안에서 열리니 끝은 꺾쇠 하나로 같다. 앞 둘은 앱 안 시트로 연다.
                    sheetRow(
                        String(localized: .settingsTerms), symbol: "doc.text.fill", tint: BookCoverPalette.color(at: 2)
                    ) {
                        model.openTerms()
                    }
                    sheetRow(
                        String(localized: .settingsPrivacy), symbol: "hand.raised.fill",
                        tint: BookCoverPalette.color(at: 3)
                    ) {
                        model.openPrivacy()
                    }
                    // 앱 안 메일 작성 창, 메일 계정이 없으면 주소 알림.
                    Button {
                        model.contactDeveloper()
                    } label: {
                        DSNavRow {
                            TileLabel(symbol: "envelope.fill", tint: BookCoverPalette.color(at: 1)) {
                                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                    Text(.settingsContact)
                                    Text(.settingsContactCaption)
                                        .dsTextStyle(.note)
                                        .foregroundStyle(DSColor.inkSecondary)
                                }
                            }
                        }
                    }
                    // 처음 한 번 안내(코치마크)를 되살린다.
                    Button {
                        model.replayGuides()
                    } label: {
                        TileLabel(symbol: "sparkles", tint: DSColor.warning) { Text(.settingsReplayTips) }
                    }
                    // 문장 글꼴(본명조)의 SIL OFL 1.1 고지.
                    NavigationLink {
                        OpenSourceLicensesView()
                    } label: {
                        TileLabel(
                            symbol: "curlybraces", tint: BookCoverPalette.color(at: 4)
                        ) {
                            Text(.settingsOpenSourceLicenses)
                        }
                    }
                }
                .foregroundStyle(DSColor.ink)
            }

            accountActions

            // 버전은 줄이 아닌 바닥글로 둔다.
            Section {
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
        // 버전 줄이 탭 바에 가리지 않게 목록 끝에 여백을 둔다.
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
        // 실패 안내는 다른 화면과 같은 가운데 캡슐(`.dsNotice`)이다.
        // VoiceOver로 읽어 주고, VoiceOver가 켜져 있으면 저절로 닫지 않는다(H-16).
        .dsNotice(model.banner, tone: .failure) { model.dismissBanner() }
        .dsNotice(model.notice) { model.dismissNotice() }
    }

    /// 맨 위 진초록 계정 카드. 게스트면 데이터가 이 폰에만 있다는 말과 "Apple로 로그인", 로그인했으면 공급자와 이메일.
    private var accountCard: some View {
        Section {
            VStack(alignment: .leading, spacing: DSSpacing.s4) {
                HStack(spacing: DSSpacing.s3) {
                    DSIconTile(size: 48, background: DSColor.brandTint) {
                        Image(systemName: "person.fill").imageScale(.large)
                    }
                    .clipShape(.circle)
                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                        if model.isGuest {
                            Text(.settingsGuestTitle).dsTextStyle(.sectionTitle)
                            Text(.settingsGuestCaption).dsTextStyle(.note)
                        } else {
                            Text(model.providerText).dsTextStyle(.sectionTitle)
                            if let email = model.emailMasked {
                                Text(email).dsTextStyle(.note)
                            }
                        }
                    }
                    .foregroundStyle(DSColor.onBrand)
                }
                .accessibilityElement(children: .combine)
                if model.isGuest {
                    Button {
                        model.startAppleSignIn()
                    } label: {
                        Label(String(localized: .settingsProvider("Apple")), systemImage: "apple.logo")
                            .dsTextStyle(.itemTitle)
                            .foregroundStyle(DSColor.brand)
                            .frame(maxWidth: .infinity, minHeight: DSSpacing.tapMin)
                            .background(DSColor.bg, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, DSSpacing.s2)
            .listRowBackground(DSColor.brand)
        } footer: {
            if model.isGuest {
                Text(.settingsGuestFooter)
            }
        }
    }

    /// 맨 아래 계정 일. 로그인했으면 로그아웃, 그리고 지우기.
    private var accountActions: some View {
        Section {
            if !model.isGuest {
                Button {
                    model.requestLogout()
                } label: {
                    TileLabel(symbol: "rectangle.portrait.and.arrow.right", tint: DSColor.inkTertiary) {
                        Text(.settingsLogout)
                    }
                }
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
            Button(role: .destructive) {
                openRoute(.accountDelete)
            } label: {
                TileLabel(symbol: "trash.fill", tint: DSColor.heart) {
                    Text(model.isGuest ? .settingsDeleteMyData : .settingsDeleteAccount)
                }
            }
        }
    }
}

/// 설정 줄 앞의 색 타일 아이콘(iOS 설정 같은 모양)과 줄 글자.
private struct TileLabel<Title: View>: View {
    let symbol: String
    let tint: Color
    @ViewBuilder let title: Title

    var body: some View {
        HStack(spacing: DSSpacing.s3) {
            Image(systemName: symbol)
                .imageScale(.small)
                .foregroundStyle(DSColor.onBook)
                .frame(width: 30, height: 30)
                .background(tint, in: .rect(cornerRadius: DSRadius.sm + 2))
                .accessibilityHidden(true)
            title
        }
    }
}

extension SettingsContent {
    /// 앱 안 시트로 문서를 여는 줄. 꺾쇠는 옆 `NavigationLink` 줄과 같은 `DSNavRow` 꺾쇠.
    fileprivate func sheetRow(
        _ title: String, symbol: String, tint: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            DSNavRow { TileLabel(symbol: symbol, tint: tint) { Text(title) } }
        }
    }
}
