import AuthenticationServices
import DesignSystem
import SwiftUI

/// 첫 화면(온보딩 Main 보드). [시작하기]는 게스트로 바로 시작하고, 계정이 있으면 Apple로 로그인한다.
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
        DSErrorHost(model.errorMessage, alignment: .center) { content(error: $0) }
    }

    private func content(error: DSInlineError?) -> some View {
        VStack(spacing: DSSpacing.s3) {
            SignInQuotes()
            error
            // 시작하기 → 게스트 계정(약관은 처음 찍기 직전에 받는다). 계정이 있으면 Apple로 로그인.
            Button(String(localized: .signInStart)) { Task { await model.startAsGuest() } }
                .dsPrimary(fullWidth: true)
                .disabled(model.isSigningIn)
            Text(.signInNoSignupCaption)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
            appleButton
            #if DEBUG
                Button("개발용 로그인") { isAskingDevName = true }
                    .dsTextStyle(.note)
                    .dsText()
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

    /// Apple이 주는 버튼 모양(H-14). 누르면 기존 흐름(`AppModel.signIn`)이 nonce를 만들고 Apple 창을 띄운다.
    /// 시작하기 아래 두 번째 버튼이라 테두리 모양으로 둔다.
    ///
    /// `SignInWithAppleButton`의 요청과 결과 콜백은 쓰지 않는다. nonce와 서버 로그인이 `AppleSignIn`, `AppModel` 안에 있어서다.
    private var appleButton: some View {
        SignInWithAppleButton(.signIn, onRequest: { _ in }, onCompletion: { _ in })
            .signInWithAppleButtonStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: DSSize.primaryButtonHeight)
            .clipShape(.capsule)
            // 시스템 테두리(.whiteOutline)는 둥근 사각형이라 캡슐로 자르면 양옆이 잘린다. 테두리는 캡슐로 직접 그린다.
            .overlay {
                if colorScheme == .light {
                    Capsule().strokeBorder(DSColor.ink, lineWidth: DSStroke.hairline)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay {
                Button {
                    Task { await model.signIn() }
                } label: {
                    Color.clear.contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: .signInWithApple))
            }
            .opacity(model.isSigningIn ? 0.5 : 1)
            .disabled(model.isSigningIn)
    }
}
