import DesignSystem
import SwiftUI

/// 시작하기 전에(`v2-Agreement`). 이용약관과 개인정보 처리방침에 각각 동의한다(AUTH-04).
struct AgreementView: View {
    @State private var model: AgreementModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(appModel: AppModel, urlOpener: any URLOpening, mode: AgreementModel.Mode = .account) {
        _model = State(initialValue: AgreementModel(appModel: appModel, urlOpener: urlOpener, mode: mode))
    }

    /// 접근성 글자 크기에서는 가로로 늘어선 것을 세로로 쌓는다(서재와 같다).
    private var stacked: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: .agreementCancel)) {
                            // 찍기 전 약관이면 시트만 닫는다(게스트로 계속 쓴다).
                            if model.mode == .beforeCapture {
                                model.cancelBeforeCapture()
                            } else {
                                Task { await model.cancel() }
                            }
                        }
                        .disabled(!model.canCancel)
                    }
                }
        }
        .alert(
            String(localized: .agreementUploadingTitle),
            isPresented: Binding(
                get: { model.logoutBlockedCount != nil },
                set: { if !$0 { model.dismissLogoutBlocked() } }
            )
        ) {
            Button(String(localized: .agreementDismiss)) { model.dismissLogoutBlocked() }
        } message: {
            Text(model.logoutBlockedMessage)
        }
    }

    /// 본문. 위 "취소" 막대 아래에 놓인다.
    private var content: some View {
        VStack(spacing: DSSpacing.s2) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    // 시작 흐름 화면(동의, 업데이트 필요)의 머리 제목은 같은 글자 역할이다.
                    Text(.agreementTitle)
                        .dsTextStyle(.screenTitle)
                        // 로그인 화면 위 시트라 "취소" 막대 바로 아래에서 시작한다(첫 진입 T1).
                        .padding(.top, DSSpacing.s2)
                    // 찍기 전에는 로그인도 함께 받는다. 진짜 문장은 Apple 계정에 쌓인다.
                    Text(model.mode == .beforeCapture ? .agreementCaptureHeader : .agreementHeader)
                        .foregroundStyle(DSColor.inkSecondary)
                    card {
                        checkRow(isOn: model.allAgreed, large: true) {
                            model.toggleAll()
                        } label: {
                            Text(.agreementAgreeAll).dsTextStyle(.itemTitle)
                        }
                    }
                    .padding(.top, DSSpacing.s4)
                    card {
                        HStack(spacing: DSSpacing.s2) {
                            checkRow(isOn: model.termsAgreed) {
                                model.termsAgreed.toggle()
                            } label: {
                                titleRow(Text(.agreementAgreeTerms), required: Text(.agreementRequired))
                            }
                            viewButton(action: model.openTerms)
                                .accessibilityLabel(String(localized: .agreementViewTerms))
                        }
                        Divider()
                        HStack(spacing: DSSpacing.s2) {
                            checkRow(isOn: model.privacyAgreed) {
                                model.privacyAgreed.toggle()
                            } label: {
                                titleRow(Text(.agreementAgreePrivacy), required: Text(.agreementRequired))
                            }
                            viewButton(action: model.openPrivacy)
                                .accessibilityLabel(String(localized: .agreementViewPrivacy))
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            if let message = model.errorMessage {
                DSInlineError(message, alignment: .center)
            }
            if model.mode == .beforeCapture {
                appleButton
            } else {
                Button(String(localized: .agreementStart)) {
                    Task { await model.start() }
                }
                .dsPrimary(fullWidth: true)
                .disabled(!model.canStart)
            }
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s6)
        .background(DSColor.bg)
    }

    /// 찍기 전 시트의 주요 버튼. 누르면 `AppModel.signInBeforeCapture`가 Apple 창을 띄운다. 두 항목에 동의해야 눌린다.
    /// 시스템 Apple 버튼은 꺼진 모양이 없어, 같은 주요 버튼에 Apple 로고를 붙인다.
    private var appleButton: some View {
        Button {
            Task { await model.start() }
        } label: {
            Label(String(localized: .agreementContinueWithApple), systemImage: "apple.logo")
        }
        .dsPrimary(fullWidth: true)
        .disabled(!model.canStart)
    }

    private func card(@ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, DSSpacing.s4)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }

    /// 필수 배지와 항목 이름. 배지는 이름 앞의 캡슐(바탕 brand-tint, 글자 brand)이다.
    /// 접근성 글자 크기에서는 이름이 배지 아래로 내려가 잘리지 않는다. VoiceOver는 체크 줄 하나로 묶어 배지와 이름을 이어 읽는다.
    private func titleRow(_ title: Text, required: Text) -> some View {
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DSSpacing.s1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: DSSpacing.s2))
        return layout {
            required
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.brand)
                .padding(.horizontal, DSSpacing.s2)
                .padding(.vertical, DSSpacing.s1)
                .background(DSColor.brandTint, in: .capsule)
                .fixedSize()
            title
                .foregroundStyle(DSColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 체크 줄 하나. 줄 전체가 버튼이고 켜지면 선택됨으로 읽힌다. 꺾쇠 버튼은 이 버튼 밖에 따로 둔다.
    private func checkRow(
        isOn: Bool,
        large: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> some View
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: DSSpacing.s3) {
                // 동그라미는 세 줄 모두 같은 크기. "모두 동의해요"는 글자 굵기로만 나눈다.
                DSCheckMark(isOn: isOn, font: .title3)
                label()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, DSSpacing.s3)
            .frame(minHeight: large ? 56 : 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isSelected)
        .accessibilityRemoveTraits(isOn ? [] : .isSelected)
    }

    /// 줄 오른쪽 꺾쇠(`DSChevron`, 설정 줄과 같은 크기와 색). 누르면 앱 안 Safari 시트로 문서를 연다. 체크 값은 바꾸지 않는다.
    /// 체크 버튼 밖의 따로 된 버튼이고, 누를 영역은 44×44pt 이상이다.
    private func viewButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DSChevron(.forward)
                .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
