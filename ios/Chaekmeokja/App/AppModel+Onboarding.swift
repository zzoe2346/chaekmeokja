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
        onboardingStore.isGuest = true
        let sample = await prepareOnboarding()
        enter(.main)
        if let sample {
            introSessionId = sample.sessionId
        }
    }

    /// 새 계정(게스트 시작, Apple로 바로 가입)의 온보딩 준비. 안내를 처음부터 보이게 하고 예시 책을 만든다.
    /// - Returns: 예시 책. 만들지 못하면(연결 등) nil이고, 그때는 온보딩 없이 홈으로 간다.
    func prepareOnboarding() async -> SampleBook? {
        // 새 계정은 처음 한 번 안내를 처음부터 본다. 서재의 옛 사용자 가이드는 온보딩이 대신한다.
        onboardingStore.resetAll()
        // 같은 앱 실행에서 앞 계정이 넘긴 안내 단계(홈 1/2 등)가 남지 않게.
        tabTips.didChangeMarks()
        let sample = try? await onboardingAPI.sampleBook()
        onboardingStore.sampleBookId = sample?.bookId
        onboardingStore.sampleSessionId = sample?.sessionId
        return sample
    }

    // MARK: 찍기 전 로그인과 약관

    /// 게스트인지. 게스트는 처음 실제로 찍기 전에 Apple 로그인과 약관 동의를 받는다.
    /// 진짜 문장은 처음부터 Apple 계정에 쌓이고, 게스트로 남는 것은 예시 책뿐이다.
    var needsAgreementBeforeCapture: Bool { isGuest }

    /// 찍기를 여는 길(스캔 버튼, 독서 시작)이 부른다. 게스트면 로그인·약관 시트를 띄우고 `then`을 미뤄 둔 뒤 false.
    /// 마치면 시트가 다 닫힌 뒤 `then`을 부른다(두 움직임이 겹치지 않게).
    func requireAgreementBeforeCapture(then action: @escaping @MainActor () -> Void) -> Bool {
        guard needsAgreementBeforeCapture else { return true }
        afterCaptureAgreement = action
        isCaptureAgreementPresented = true
        return false
    }

    /// 로그인·약관 시트의 Apple 버튼. Apple 창 → 게스트 계정에 Apple 붙이기 → 약관 동의.
    ///
    /// 그 Apple 계정이 이미 있으면 그 계정으로 바뀐다. 게스트 계정(예시 책)은 버리고 기기의 게스트 데이터도 비운다.
    /// 붙인 뒤 약관 동의가 실패하면 시트에 남는다. 다시 누르면 붙이기는 건너뛰고 약관만 다시 보낸다.
    /// - Throws: Apple 창의 오류(취소 포함), `APIError`, 약관이 다시 바뀌면 `AgreementError.versionChanged`.
    func signInBeforeCapture() async throws {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if isGuest {
            let credential = try await appleSignIn.credential()
            let guestID: String
            if let userID {
                guestID = userID
            } else {
                guestID = try await meAPI.me().id
            }
            let switched = try await authAPI.link(apple: credential, guestUserID: guestID)
            if switched {
                // 이미 있던 Apple 계정. 게스트로 받은 예시 책과 화면 데이터를 남기지 않는다.
                // 미룬 일(독서 시작)은 게스트의 책을 가리키니 버리고, 시트가 닫히면 탭 화면을 새로 만든다.
                afterCaptureAgreement = nil
                rebuildsTabsAfterAgreement = true
                libraryCache.clear()
                photoLoader.clear()
                dataStore.clear()
                drawer.clear()
                onboardingStore.sampleBookId = nil
                onboardingStore.sampleSessionId = nil
                configStore.clearConfirmedAgreements()
            }
            isGuest = false
            onboardingStore.isGuest = false
            if let me = try? await meAPI.me() {
                userID = me.id
                configStore.saveUserID(me.id)
            }
        }
        try await confirmCaptureAgreements()
        isCaptureAgreementPresented = false
    }

    /// 지금 버전 약관에 동의한다. 422(그사이 버전이 바뀜)면 새 버전을 받아 한 번만 다시 보낸다(사용자는 방금 동의했다).
    private func confirmCaptureAgreements() async throws {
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
        if rebuildsTabsAfterAgreement {
            rebuildsTabsAfterAgreement = false
            tabsRevision += 1
        }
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
        let ownsSample = onboardingStore.isGuest || (userID != nil && onboardingStore.sampleUserId == userID)
        guard state == .main, presentedSession == nil, ownsSample,
            let sessionId = onboardingStore.sampleSessionId, !sessionId.isEmpty,
            !onboardingStore.hasSeen(.review)
        else { return }
        coachSessionId = sessionId
        presentedSession = .review(sessionId: sessionId)
    }

    /// 홈 체험 카드를 보일지 다시 정한다. 예시 책을 만든 계정에서 ✕로 닫기 전까지 보인다.
    func refreshTryCard() {
        let store = onboardingStore
        let hasSample = !(store.sampleSessionId ?? "").isEmpty
        // 같은 폰에서 다른 계정으로 바꾸면 앞 계정의 예시 책 값이 남아 있다.
        let ownsSample = store.isGuest || (userID != nil && store.sampleUserId == userID)
        showsTryCard = hasSample && ownsSample && !store.tryCardDismissed
    }

    /// 홈 체험 카드의 ✕. 닫음은 기기에 남는다.
    func dismissTryCard() {
        onboardingStore.tryCardDismissed = true
        refreshTryCard()
    }

    /// 홈 체험 카드를 눌렀다. 예시 책 되짚어 보기를 안내 없이 연습 자리로 연다.
    func openSamplePractice() {
        guard state == .main, presentedSession == nil,
            let sessionId = onboardingStore.sampleSessionId, !sessionId.isEmpty
        else { return }
        activeReviewCoach = nil
        coachSessionId = nil
        practiceSessionId = sessionId
        presentedSession = .review(sessionId: sessionId)
    }

    /// 그 세션이 홈 체험 카드로 연 연습 자리인지.
    func isSamplePractice(sessionId: String) -> Bool {
        // 안내와 함께 여는 체험은 연습 자리가 아니다. 앞서 연 연습의 값이 남아 있어도 마치기가 "닫기"로 바뀌지 않게.
        practiceSessionId == sessionId && coachSessionId != sessionId
    }

    /// 되짚어 보기 코치마크가 끝났다(완료나 건너뛰기).
    func finishReviewCoach() {
        onboardingStore.markSeen(.review)
        coachSessionId = nil
        activeReviewCoach = nil
        refreshTryCard()
    }

    /// 그 세션의 되짚어 보기가 띄울 코치마크. 예시 책 세션이 아니면 nil. 같은 세션이면 같은 것을 돌려준다.
    func reviewCoach(sessionId: String) -> ReviewCoach? {
        guard coachSessionId == sessionId else { return nil }
        if let coach = activeReviewCoach, coach.sessionId == sessionId { return coach }
        let coach = ReviewCoach(sessionId: sessionId) { [weak self] in
            self?.finishReviewCoach()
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
