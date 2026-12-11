import APIClient
import AuthenticationServices
import DesignSystem
import Observation

/// 동의 화면 모델(AUTH-04). 이용약관과 개인정보 처리방침이 모두 켜져야 시작할 수 있다.
@MainActor
@Observable
final class AgreementModel {
    var termsAgreed = false
    var privacyAgreed = false
    private(set) var isSubmitting = false
    private(set) var errorMessage: String?
    /// "취소"(로그아웃)가 도는 중이면 true.
    private(set) var isCancelling = false
    /// 안 올라간 사진 때문에 취소가 막혔을 때 그 수. 알림을 띄운다.
    private(set) var logoutBlockedCount: Int?

    /// 두 항목이 모두 켜짐. "모두 동의해요"의 체크.
    var allAgreed: Bool { termsAgreed && privacyAgreed }

    /// 시작하기와 취소는 서로 도는 동안 꺼진다. 동의는 서버에 남았는데 앱은 로그아웃되는 엇갈림을 막는다.
    var canStart: Bool { allAgreed && !isSubmitting && !isCancelling }

    var canCancel: Bool { !isSubmitting && !isCancelling }

    /// 누가 동의하는지.
    enum Mode: Equatable {
        /// 이미 로그인한 계정(약관 버전이 바뀜 등). 취소는 로그아웃.
        case account
        /// 게스트가 처음 찍기 직전. Apple로 로그인하고 동의하면 찍기를 연다. 취소는 시트만 닫는다.
        case beforeCapture
    }

    let mode: Mode
    private let appModel: AppModel
    private let urlOpener: any URLOpening

    init(appModel: AppModel, urlOpener: any URLOpening, mode: Mode = .account) {
        self.appModel = appModel
        self.urlOpener = urlOpener
        self.mode = mode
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
            switch mode {
            case .account: try await appModel.confirmAgreements()
            case .beforeCapture: try await appModel.signInBeforeCapture()
            }
            showError(nil)
        } catch let error as ASAuthorizationError where error.code == .canceled {
            showError(nil)
        } catch AgreementError.versionChanged {
            showError(String(localized: .agreementVersionChanged))
        } catch {
            showError(ErrorText.message(for: error, failed: .confirm))
        }
    }

    /// 실패 줄이 버튼 위에 흐려지며 들어오고 나간다.
    private func showError(_ message: String?) {
        DSMotion.perform { errorMessage = message }
    }

    /// "취소". 설정의 로그아웃과 같은 `AppModel.logout()`으로 로그인 화면에 돌아간다.
    ///
    /// 안 올라간 사진이 있으면 로그아웃하지 않고 동의 화면에 남아 알림을 띄운다.
    func cancel() async {
        guard canCancel else { return }
        isCancelling = true
        defer { isCancelling = false }
        if case .blocked(let count) = await appModel.logout() {
            logoutBlockedCount = count
        }
    }

    /// 찍기 전 약관 "취소". 시트를 닫고 미뤄 둔 찍기를 버린다.
    func cancelBeforeCapture() {
        appModel.cancelCaptureAgreement()
    }

    var logoutBlockedMessage: String {
        String(localized: .agreementLogoutBlockedMessage(logoutBlockedCount ?? 0))
    }

    func dismissLogoutBlocked() {
        logoutBlockedCount = nil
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
