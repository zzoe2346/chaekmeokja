import AuthenticationServices
import DesignSystem
import SwiftUI

/// S01 로그인(`v2-Login`).
struct SignInView: View {
    @State private var model: SignInModel
    @Environment(\.colorScheme) private var colorScheme
    #if DEBUG
        @State private var isAskingDevName = false
    #endif

    init(appModel: AppModel) {
        _model = State(initialValue: SignInModel(appModel: appModel))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Spacer()
            // 앱 아이콘과 같은 그림(검정 바탕 "인생 / 문장.", SEO-262). 홈 화면에서 앱으로 이어지게(QA6-07).
            // 그림이 앱 이름이라 이름 글자를 따로 두지 않고, VoiceOver에는 이름을 제목으로 읽힌다.
            // 그림이 타일 바탕(브랜드 색, SEO-205)보다 사방 1pt 크게 덮어 둥근 가장자리에 초록이 비치지 않는다.
            // 다크에서는 검정 타일이 바탕에 묻히지 않게 가는 테두리를 두른다.
            DSIconTile(size: DSSize.heroIcon, background: DSColor.brand) {
                Image("AppLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: DSSize.heroIcon + 2, height: DSSize.heroIcon + 2)
                    .clipShape(.rect(cornerRadius: DSRadius.lg + 1))
                    .overlay {
                        if colorScheme == .dark {
                            RoundedRectangle(cornerRadius: DSRadius.lg + 1)
                                .strokeBorder(DSColor.separator, lineWidth: DSStroke.hairline)
                        }
                    }
            }
            .accessibilityRepresentation {
                Text(.signInAppName)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(.signInTagline)
                .dsTextStyle(.body)
                .foregroundStyle(DSColor.inkSecondary)
            Spacer()
            if let message = model.errorMessage {
                DSInlineError(message, alignment: .center)
            }
            appleButton
            #if DEBUG
                Button("개발용 로그인") { isAskingDevName = true }
                    .frame(maxWidth: .infinity)
                    .disabled(model.isSigningIn)
                    .alert("개발용 로그인", isPresented: $isAskingDevName) {
                        TextField("이름", text: $model.developmentName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("로그인") { Task { await model.signInForDevelopment() } }
                        Button("취소", role: .cancel) {}
                    } message: {
                        Text("같은 이름이면 같은 계정이에요")
                    }
            #endif
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.bottom, DSSpacing.s6)
        .background(DSColor.bg)
    }

    /// Apple이 주는 버튼 모양(H-14, QA1-11). 누르면 기존 흐름(`AppModel.signIn`)이 nonce를 만들고 Apple 창을 띄운다.
    ///
    /// `SignInWithAppleButton`의 요청과 결과 콜백은 쓰지 않는다. nonce와 서버 로그인이 `AppleSignIn`, `AppModel` 안에 있어서다.
    private var appleButton: some View {
        SignInWithAppleButton(.continue, onRequest: { _ in }, onCompletion: { _ in })
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(maxWidth: .infinity)
            .frame(height: DSSize.primaryButtonHeight)
            .clipShape(.capsule)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay {
                Button {
                    Task { await model.signIn() }
                } label: {
                    Color.clear.contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: .signInContinueWithApple))
            }
            .opacity(model.isSigningIn ? 0.5 : 1)
            .disabled(model.isSigningIn)
    }
}
