import APIClient
import AuthenticationServices
import Observation

/// S01 화면 모델. 로그인은 `AppModel`이 하고, 여기서는 오류 문구만 정한다.
@MainActor
@Observable
final class SignInModel {
    private(set) var errorMessage: String?
    private(set) var isSigningIn = false

    private let appModel: AppModel

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    func signIn() async {
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            try await appModel.signIn()
            errorMessage = nil
        } catch let error as ASAuthorizationError where error.code == .canceled {
            errorMessage = nil
        } catch APIError.network {
            errorMessage = "인터넷에 연결되어 있지 않아요"
        } catch {
            errorMessage = "로그인하지 못했어요. 다시 해 주세요"
        }
    }

    #if DEBUG
        /// 개발용 로그인(Debug 빌드만). 서버가 꺼져 있으면 404라 주소와 `AUTH_DEV_LOGIN`을 알려 준다.
        func signInForDevelopment() async {
            isSigningIn = true
            defer { isSigningIn = false }
            do {
                try await appModel.signInForDevelopment(name: "tester")
                errorMessage = nil
            } catch APIError.network {
                errorMessage = "서버에 닿지 못했어요. Mac과 같은 와이파이인지 봐 주세요"
            } catch {
                errorMessage = "개발용 로그인이 꺼져 있어요. 서버 .env의 AUTH_DEV_LOGIN을 봐 주세요"
            }
        }
    #endif
}
