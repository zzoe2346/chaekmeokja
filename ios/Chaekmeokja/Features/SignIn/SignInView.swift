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
            // 앱 아이콘과 같은 그림(먹힌 크림 책, 딥 그린 바탕). 홈 화면에서 앱으로 이어지게(QA6-07).
            Image("AppLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .background(Color("LogoBackground"), in: .rect(cornerRadius: DSRadius.lg))
                .accessibilityHidden(true)
            Text("책먹자")
                .font(.largeTitle.bold())
            Text("책에 표시한 문장을 모아 두고\n해볼 것으로 이어 가요")
                .font(.body)
                .foregroundStyle(DSColor.inkSecondary)
            Spacer()
            if let message = model.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(DSColor.warning)
                    .frame(maxWidth: .infinity)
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
                .accessibilityLabel("Apple로 계속하기")
            }
            .opacity(model.isSigningIn ? 0.5 : 1)
            .disabled(model.isSigningIn)
    }
}
