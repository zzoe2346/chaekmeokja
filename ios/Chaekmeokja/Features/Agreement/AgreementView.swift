import DesignSystem
import SwiftUI

/// 시작하기 전에(`v2-Agreement`). 나이 확인, 이용약관, 개인정보 처리방침, AI 처리에 각각 동의한다(AUTH-04, AUTH-05).
struct AgreementView: View {
    @State private var model: AgreementModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 세로로 쌓을 때 "보기"를 체크 원 오른쪽 글자 줄에 맞추는 들여쓰기(원 폭 + 간격). 글자 크기를 따라 커진다
    @ScaledMetric(relativeTo: .title3) private var checkIndent: CGFloat = 30

    init(appModel: AppModel, urlOpener: any URLOpening) {
        _model = State(initialValue: AgreementModel(appModel: appModel, urlOpener: urlOpener))
    }

    /// 접근성 글자 크기에서는 가로로 늘어선 것을 세로로 쌓는다(QA12-01, 서재 QA3-02와 같다).
    private var stacked: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: DSSpacing.s2) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Text("시작하기 전에")
                        .font(.title.bold())
                        .padding(.top, 96)
                    Text("책먹자를 쓰려면 아래 내용에 동의해 주세요")
                        .foregroundStyle(DSColor.inkSecondary)
                    card {
                        checkRow(isOn: model.allAgreed, large: true) {
                            model.toggleAll()
                        } label: {
                            Text("모두 동의해요").font(.title3.weight(.semibold))
                        }
                    }
                    .padding(.top, DSSpacing.s6)
                    card {
                        rowLayout(alignment: .center) {
                            checkRow(isOn: model.ageConfirmed) {
                                model.ageConfirmed.toggle()
                            } label: {
                                titleRow(Text("만 14세 이상이에요"), required: Text("필수"))
                            }
                            viewSlotPlaceholder
                        }
                        Divider()
                        rowLayout(alignment: .center) {
                            checkRow(isOn: model.termsAgreed) {
                                model.termsAgreed.toggle()
                            } label: {
                                titleRow(Text("이용약관에 동의해요"), required: Text("필수"))
                            }
                            viewButton(action: model.openTerms)
                                .accessibilityLabel("이용약관 보기")
                        }
                        Divider()
                        rowLayout(alignment: .center) {
                            checkRow(isOn: model.privacyAgreed) {
                                model.privacyAgreed.toggle()
                            } label: {
                                titleRow(Text("개인정보 처리방침에 동의해요"), required: Text("필수"))
                            }
                            viewButton(action: model.openPrivacy)
                                .accessibilityLabel("개인정보 처리방침 보기")
                        }
                        Divider()
                        rowLayout(alignment: .top) {
                            checkRow(isOn: model.aiAgreed) {
                                model.aiAgreed.toggle()
                            } label: {
                                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                    titleRow(Text("AI 처리에 동의해요"), required: Text("필수"))
                                    Text("사진에서 뽑은 문장을 외부 AI 서비스로 보내 추천 문장, 연관 문장, 해보기를 만들어요")
                                        .font(.subheadline)
                                        .foregroundStyle(DSColor.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            viewButton(action: model.openAIProcessing)
                                .accessibilityLabel("AI 처리 보기")
                                .padding(.top, stacked ? 0 : DSSpacing.s1)
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            if let message = model.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(DSColor.warning)
                    .frame(maxWidth: .infinity)
            }
            Button("시작하기") {
                Task { await model.start() }
            }
            .dsPrimary(fullWidth: true)
            .disabled(!model.canStart)
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s6)
        .background(DSColor.bg)
    }

    private func card(@ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, DSSpacing.s4)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
    }

    /// 체크 줄과 "보기"를 놓는 틀. 보통은 가로, 접근성 글자 크기에서는 "보기"가 체크 줄 아래로 내려간다.
    private func rowLayout(alignment: VerticalAlignment, @ViewBuilder content: () -> some View) -> some View {
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: DSSpacing.s2))
        return layout {
            content()
        }
    }

    /// 항목 이름과 오른쪽 표시(`required`). 접근성 글자 크기에서는 표시가 이름 아래로 내려간다.
    /// VoiceOver는 체크 줄 하나로 묶어 이름과 표시를 이어 읽는다.
    private func titleRow(_ title: Text, required: Text) -> some View {
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DSSpacing.s1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: DSSpacing.s2))
        return layout {
            title
                .foregroundStyle(DSColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            required
                .font(.subheadline)
                .foregroundStyle(DSColor.inkSecondary)
        }
    }

    /// 체크 줄 하나. 줄 전체가 버튼이고 켜지면 선택됨으로 읽힌다. 보기 버튼은 이 버튼 밖에 따로 둔다.
    private func checkRow(
        isOn: Bool,
        large: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> some View
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: DSSpacing.s3) {
                DSCheckMark(isOn: isOn, font: large ? .title2 : .title3)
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

    /// 보기. 누르면 Safari로 문서를 연다. 체크 값은 바꾸지 않는다.
    /// 세로로 쌓을 때는 체크 원 오른쪽 글자 줄에 맞춰 들여 쓴다.
    private func viewButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("보기")
                .font(.subheadline)
                .foregroundStyle(DSColor.brand)
                .frame(minWidth: 44, minHeight: 44, alignment: stacked ? .leading : .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.leading, stacked ? checkIndent : 0)
        .padding(.bottom, stacked ? DSSpacing.s2 : 0)
    }

    /// "보기"가 없는 줄의 빈 보기 자리. 네 줄의 "필수"가 같은 열에 서게 한다(QA12-03). 세로로 쌓을 때는 두지 않는다.
    @ViewBuilder private var viewSlotPlaceholder: some View {
        if !stacked {
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }
}
