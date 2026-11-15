import APIClient
import Observation

/// 동의 화면 모델(AUTH-04). 이용약관과 개인정보 처리방침이 모두 켜져야 시작할 수 있다.
@MainActor
@Observable
final class AgreementModel {
    var termsAgreed = false
    var privacyAgreed = false
    private(set) var isSubmitting = false
    private(set) var errorMessage: String?

    /// 두 항목이 모두 켜짐. "모두 동의해요"의 체크.
    var allAgreed: Bool { termsAgreed && privacyAgreed }

    var canStart: Bool { allAgreed && !isSubmitting }

    private let appModel: AppModel
    private let urlOpener: any URLOpening

    init(appModel: AppModel, urlOpener: any URLOpening) {
        self.appModel = appModel
        self.urlOpener = urlOpener
    }

    /// "모두 동의해요". 둘 다 켜져 있으면 둘을 끄고, 아니면(하나만 켜졌어도) 둘을 켠다.
    func toggleAll() {
        let next = !allAgreed
        termsAgreed = next
        privacyAgreed = next
    }

    /// "시작하기". 422 뒤에도 체크는 그대로 두고, 사용자가 다시 누른다.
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
