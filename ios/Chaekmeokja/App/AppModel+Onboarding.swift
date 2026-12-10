import APIClient
import AuthenticationServices
import DesignSystem
import Foundation

/// 게스트 시작, 찍기 전 약관 동의, 온보딩 흐름(첫 화면 → 찍는 영상 → 예시 책 되짚어 보기 → 결산 → 알림 → 홈).
extension AppModel {
    /// 첫 화면 "시작하기". 게스트 계정을 만들고 예시 책을 만든 뒤 영상으로 간다.
    ///
    /// 약관은 여기서 받지 않는다. 게스트와 예시 책에는 개인정보가 없고, 처음 찍기 직전에 받는다
    /// (`requireAgreementBeforeCapture`). 게스트 토큰이 이미 있으면(앞 시도가 중간에 실패) 새로 만들지 않는다.
    /// 예시 책을 만들지 못해도(연결 등) 홈으로 간다. 온보딩만 건너뛴다.
    /// - Throws: `APIError`. 상태는 `.signIn`에 남는다.
    func startAsGuest() async throws {
        guard !isAuthenticating, state == .signIn else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if tokenStore.load() == nil {
            try await authAPI.loginAsGuest()
        }
        if config == nil {
            let fresh = try await appConfigAPI.appConfig()
            configStore.saveConfig(fresh)
            config = fresh
        }
        if let me = try? await meAPI.me() {
            userID = me.id
            configStore.saveUserID(me.id)
        }
        isGuest = true
        // 새 게스트는 처음 한 번 안내를 처음부터 본다. 서재의 옛 사용자 가이드는 온보딩이 대신한다.
        onboardingStore.resetAll()
        // 같은 앱 실행에서 앞 계정이 넘긴 안내 단계(홈 1/2 등)가 남지 않게.
        tabTips.didChangeMarks()
        onboardingStore.isGuest = true
        GuideStore(defaults: .standard).markSeen()
        let sample = try? await onboardingAPI.sampleBook()
        onboardingStore.sampleBookId = sample?.bookId
        onboardingStore.sampleSessionId = sample?.sessionId
        enter(.main)
        if let sample {
            introSessionId = sample.sessionId
        }
    }

    // MARK: 찍기 전 약관

    /// 게스트가 지금 버전 약관에 아직 동의하지 않았는지. 사진(사용자 데이터)이 처음 생기기 전에 한 번 받는다.
    var needsAgreementBeforeCapture: Bool {
        guard isGuest, let config else { return false }
        return configStore.loadConfirmedAgreements() != config.agreements
    }

    /// 찍기를 여는 길(스캔 버튼, 독서 시작)이 부른다. 동의가 필요하면 약관 시트를 띄우고 `then`을 미뤄 둔 뒤 false.
    /// 동의하면 시트가 다 닫힌 뒤 `then`을 부른다(두 움직임이 겹치지 않게).
    func requireAgreementBeforeCapture(then action: @escaping @MainActor () -> Void) -> Bool {
        guard needsAgreementBeforeCapture else { return true }
        afterCaptureAgreement = action
        isCaptureAgreementPresented = true
        return false
    }

    /// 찍기 전 약관 시트 "시작하기". 422(그사이 버전이 바뀜)면 새 버전을 받아 한 번만 다시 보낸다(사용자는 방금 동의했다).
    /// - Throws: 다시 보내도 422면 `AgreementError.versionChanged`, 그 밖은 `APIError`.
    func confirmAgreementsBeforeCapture() async throws {
        guard var agreements = config?.agreements else { return }
        do {
            try await agreementAPI.confirmAgreements(agreements)
        } catch APIError.server(status: 422, _, _) {
            let fresh = try await appConfigAPI.appConfig()
            configStore.saveConfig(fresh)
            config = fresh
            agreements = fresh.agreements
            do {
                try await agreementAPI.confirmAgreements(agreements)
            } catch APIError.server(status: 422, _, _) {
                throw AgreementError.versionChanged
            }
        }
        configStore.saveConfirmedAgreements(agreements)
        isCaptureAgreementPresented = false
    }

    /// 찍기 전 약관 시트 "취소". 미뤄 둔 일을 버린다.
    func cancelCaptureAgreement() {
        afterCaptureAgreement = nil
        isCaptureAgreementPresented = false
    }

    /// 약관 시트가 다 닫힌 뒤(`onDismiss`). 동의했으면 미뤄 둔 찍기를 연다.
    func captureAgreementDismissed() {
        let action = afterCaptureAgreement
        afterCaptureAgreement = nil
        guard !needsAgreementBeforeCapture else { return }
        action?()
    }

    /// 영상 "문장 고르러 가기", 건너뛰기, 끝. 같은 전체 화면 안에서 예시 책 되짚어 보기로 바꾼다.
    func finishIntro() {
        guard let sessionId = introSessionId else { return }
        if !sessionId.isEmpty {
            if !onboardingStore.hasSeen(.review) {
                coachSessionId = sessionId
            }
            presentedSession = .review(sessionId: sessionId)
        }
        introSessionId = nil
    }

    /// 앱을 다시 열었는데 체험(예시 책 되짚어 보기)을 끝내지 않았으면 홈 대신 체험으로 돌아간다.
    /// 영상 중에 껐으면 영상은 건너뛴다. 안내는 처음 단계부터 다시 보인다.
    func resumeOnboardingIfNeeded() {
        guard state == .main, presentedSession == nil, onboardingStore.isGuest,
            let sessionId = onboardingStore.sampleSessionId, !sessionId.isEmpty,
            !onboardingStore.hasSeen(.review)
        else { return }
        coachSessionId = sessionId
        presentedSession = .review(sessionId: sessionId)
    }

    /// 되짚어 보기 코치마크가 끝났다(완료나 건너뛰기).
    func finishReviewCoach() {
        onboardingStore.markSeen(.review)
        coachSessionId = nil
        activeReviewCoach = nil
    }

    /// 그 세션의 되짚어 보기가 띄울 코치마크. 예시 책 세션이 아니면 nil. 같은 세션이면 같은 것을 돌려준다.
    func reviewCoach(sessionId: String) -> ReviewCoach? {
        guard coachSessionId == sessionId else { return nil }
        if let coach = activeReviewCoach, coach.sessionId == sessionId { return coach }
        let coach = ReviewCoach(sessionId: sessionId) { [weak self] in
            self?.finishReviewCoach()
            DSNoticeCenter.shared.show(String(localized: .coachReviewFinished), tone: .done)
        }
        activeReviewCoach = coach
        return coach
    }

    // MARK: 개발 도구

    #if DEBUG
        /// 온보딩 처음부터: 이 계정에서 나가고(서버 로그아웃) 로컬 온보딩·안내 상태를 지운 뒤 첫 화면으로.
        /// 다음 [시작하기]가 새 게스트를 만든다.
        func restartOnboardingForDevelopment() async {
            await authAPI.logout()
            clearSignedInData()
            onboardingStore.resetAll()
            enter(.signIn)
        }

        /// 온보딩 단계로 바로 가기. 예시 책이 없으면 서버에 만든다(같은 계정은 같은 책).
        enum OnboardingStep {
            case video, review, summary
        }

        func jumpToOnboardingStep(_ step: OnboardingStep) async {
            guard state == .main else { return }
            presentedSession = nil
            guard let sample = try? await onboardingAPI.sampleBook() else {
                DSNoticeCenter.shared.show("예시 책을 만들지 못했어요", tone: .failure)
                return
            }
            onboardingStore.sampleBookId = sample.bookId
            onboardingStore.sampleSessionId = sample.sessionId
            switch step {
            case .video:
                introSessionId = sample.sessionId
            case .review:
                coachSessionId = sample.sessionId
                presentedSession = .review(sessionId: sample.sessionId)
            case .summary:
                presentedSession = .summary(sessionId: sample.sessionId)
            }
        }
    #endif
}
