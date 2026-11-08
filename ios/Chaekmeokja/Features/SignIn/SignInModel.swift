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
}
