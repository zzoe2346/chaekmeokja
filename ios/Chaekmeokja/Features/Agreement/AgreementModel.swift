import APIClient
import Observation

/// 나이 확인과 약관 화면 모델(AUTH-04).
@MainActor
@Observable
final class AgreementModel {
    var ageConfirmed = false
    private(set) var isSubmitting = false
    private(set) var errorMessage: String?

    var canStart: Bool { ageConfirmed && !isSubmitting }

    private let appModel: AppModel
    private let urlOpener: any URLOpening

    init(appModel: AppModel, urlOpener: any URLOpening) {
        self.appModel = appModel
        self.urlOpener = urlOpener
    }

    /// "시작하기".
    func start() async {
        guard canStart else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await appModel.confirmAgreements()
            errorMessage = nil
        } catch AgreementError.versionChanged {
            errorMessage = "약관이 바뀌었어요. 확인하고 다시 시작하기를 눌러 주세요"
        } catch APIError.network {
            errorMessage = "인터넷에 연결되어 있지 않아요"
        } catch {
            errorMessage = "확인하지 못했어요. 다시 해 주세요"
        }
    }

    func openTerms() {
        guard let url = AppLinks.url(forInfoKey: "TermsURL") else { return }
        urlOpener.open(url)
    }

    func openPrivacy() {
        guard let url = AppLinks.url(forInfoKey: "PrivacyURL") else { return }
        urlOpener.open(url)
    }
}
