import DesignSystem
import SwiftUI

/// S01 로그인(`v2-Login`).
struct SignInView: View {
    @State private var model: SignInModel

    init(appModel: AppModel) {
        _model = State(initialValue: SignInModel(appModel: appModel))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Spacer()
            Image(systemName: "quote.opening")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(DSColor.onBrand)
                .frame(width: 72, height: 72)
                .background(DSColor.brand, in: .rect(cornerRadius: 18))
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
            Button {
                Task { await model.signIn() }
            } label: {
                Label("Apple로 계속하기", systemImage: "apple.logo")
            }
            .dsPrimary()
            .disabled(model.isSigningIn)
            #if DEBUG
                Button("개발용 로그인") {
                    Task { await model.signInForDevelopment() }
                }
                .frame(maxWidth: .infinity)
                .disabled(model.isSigningIn)
            #endif
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.bottom, DSSpacing.s6)
        .background(DSColor.bg)
    }
}
