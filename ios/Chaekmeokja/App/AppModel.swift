import APIClient
import Foundation
import Observation

/// 앱 루트 상태와 시작 분기. 로그인 상태는 여기만 갖는다.
@MainActor
@Observable
final class AppModel {
    private(set) var state: AppState = .launching {
        didSet { stateDidChange(from: oldValue) }
    }
    /// `.launchFailed`가 연결 실패(시간 초과 포함) 때문인지.
    private(set) var isLaunchFailedOffline = false
    /// 시작 실패 화면 본문. 연결 실패면 "인터넷에 연결되어 있지 않아요", 그 밖은 "잠시 뒤에 다시 해 주세요"(SEO-230).
    var launchFailedMessage: String { isLaunchFailedOffline ? ErrorText.offline : ErrorText.retryLater }
    /// 떠 있는 독서 세션 화면(서재 위 전체 화면). 띄우는 곳은 `presentSession(_:)` 하나다.
    private(set) var presentedSession: SessionRoute?
    /// 해보기 제안을 받을지 먼저 묻는지. 되짚어 보기 마치기 뒤에만 참이다(서재 "이어서 하기"는 이미 받은 제안).
    private(set) var actionAsksFirst = false
    /// 세션 화면을 닫으며 서재에 띄울 문구(독서 끝 404 "독서를 찾지 못했어요"). 서재가 보이면 지운다.
    private(set) var libraryNotice: String?
    /// 떠 있는 복습 카드(S16).
    private(set) var reviewCard: ReviewCardModel?
    /// `.main` 전에 누른 푸시. `.main`이 되면 열고, `.signIn`·`loggedOut`이면 버린다. (위험: 권한)
    private(set) var pendingReviewCard: ReviewCardRoute?
    var selectedTab: MainTab = .home
    /// 지금 쓰는 설정(받은 값, 받지 못했으면 기기에 둔 값).
    private(set) var config: AppConfig?
    /// 로그인한 사용자 ID(`GET /me`, 연결이 없으면 기기에 둔 값). 서재 캐시 이름에 쓴다.
    private(set) var userID: String? {
        didSet { userDidChange() }
    }
    /// 이 사용자의 사진 업로드 큐. 화면은 보기만 한다. 사진 폴더가 없으면(테스트) nil.
    private(set) var uploadQueue: UploadQueue?

    /// `start()`가 도는 중이면 true. 겹친 호출은 무시한다.
    private var isStarting = false
    /// 로그인이나 로그아웃이 도는 중이면 true. 하나가 도는 동안 다른 것은 무시한다.
    private var isAuthenticating = false

    private let appVersion: String
    private let tokenStore: any TokenStore
    private let appConfigAPI: any AppConfigAPI
    /// 시작 요청 제한 시간(`LaunchTimeout`)을 재는 시계. 테스트는 손으로 미는 시계를 넣는다.
    private let launchClock: any Clock<Duration>
    let meAPI: any MeAPI
    private let configStore: AppConfigStore
    let urlOpener: any URLOpening
    private let agreementAPI: any AgreementAPI
    let libraryCache: LibraryCache
    let libraryAPI: any LibraryAPI
    let booksAPI: any BooksAPI
    let bookAddAPI: any BookAddAPI
    /// 책 검색 연결. 실제로 쓰는지는 app-config `bookSearchEnabled`가 정한다(`bookSearch`).
    let bookSearchService: (any BookSearchAPI)?

    /// 책 추가 시트가 쓸 책 검색. 서버가 검색을 켰다고 할 때(app-config `bookSearchEnabled`)만 있다.
    var bookSearch: (any BookSearchAPI)? {
        config?.bookSearchEnabled == true ? bookSearchService : nil
    }
    let highlightsAPI: any HighlightsAPI
    let allBooksAPI: any AllBooksAPI
    let highlightDetailAPI: any HighlightDetailAPI
    let highlightEditAPI: any HighlightEditAPI
    /// 서버 데이터(문장, 책, 해보기)를 갖는 곳 하나(ADR 0038). 여기서 만들고 앱 루트가 `.environment`로 내린다. 화면은 `@Environment(DataStore.self)`로 받는다. 로그아웃에 비운다.
    let dataStore: DataStore
    let actionsAPI: any ActionsAPI
    let bookDetailAPI: any BookDetailAPI
    let bookEditAPI: any BookEditAPI
    let sessionStartAPI: any SessionStartAPI
    let sessionReadingAPI: any SessionReadingAPI
    let sessionCancelAPI: any SessionCancelAPI
    let reviewAPI: any ReviewAPI
    let reviewSentencesAPI: any ReviewSentencesAPI
    let reviewSaveAPI: any ReviewSaveAPI
    let reviewRecommendAPI: any ReviewRecommendAPI
    let actionSuggestionAPI: any ActionSuggestionAPI
    let sessionSummaryAPI: any SessionSummaryAPI
    let statsAPI: any StatsAPI
    let settingsAPI: any SettingsAPI
    private let deviceUnregisterAPI: any DeviceUnregisterAPI
    private let accountDeleteAPI: any AccountDeleteAPI
    private let photoUploadAPI: any PhotoUploadAPI
    private let backgroundUploader: any BackgroundUploader
    /// 사진 큐를 둘 곳(Application Support). nil이면 큐를 만들지 않는다.
    private let photoRootDirectory: URL?
    /// 원본 사진 메모리 캐시. 로그아웃에 비운다.
    let photoLoader: PhotoImageLoader
    let photosAPI: any PhotosAPI
    /// 푸시 토큰 등록. ③·⑤가 `registerIfAuthorized()`를 부른다.
    let pushRegistrar: PushRegistrar
    private let authAPI: any AuthAPI
    private let appleSignIn: AppleSignIn
    /// 알림 권한 자리. 설정 화면이 묻는다.
    let notificationAuthorizer: any NotificationAuthorizing

    init(
        appVersion: String,
        tokenStore: any TokenStore,
        appConfigAPI: any AppConfigAPI,
        meAPI: any MeAPI,
        configStore: AppConfigStore,
        urlOpener: any URLOpening,
        agreementAPI: any AgreementAPI = NoAgreementAPI(),
        libraryCache: LibraryCache = LibraryCache(),
        libraryAPI: any LibraryAPI = NoLibraryAPI(),
        booksAPI: any BooksAPI = NoBooksAPI(),
        bookAddAPI: any BookAddAPI = NoBookAddAPI(),
        bookSearchAPI: (any BookSearchAPI)? = nil,
        highlightsAPI: any HighlightsAPI = NoHighlightsAPI(),
        allBooksAPI: any AllBooksAPI = NoAllBooksAPI(),
        highlightDetailAPI: any HighlightDetailAPI = NoHighlightDetailAPI(),
        highlightEditAPI: any HighlightEditAPI = NoHighlightEditAPI(),
        highlightFeelingAPI: any HighlightFeelingAPI = NoHighlightFeelingAPI(),
        actionsAPI: any ActionsAPI = NoActionsAPI(),
        bookDetailAPI: any BookDetailAPI = NoBookDetailAPI(),
        bookEditAPI: any BookEditAPI = NoBookEditAPI(),
        authAPI: any AuthAPI = NoAuthAPI(),
        appleSignIn: AppleSignIn = AppleSignIn(authorizer: SystemAppleAuthorizer()),
        photosAPI: any PhotosAPI = NoPhotosAPI(),
        imageFetcher: any ImageDataFetching = EphemeralImageFetcher(),
        notificationAuthorizer: any NotificationAuthorizing = NoNotificationAuthorizer(),
        remoteRegisterer: any RemoteNotificationRegistering = NoRemoteNotificationRegisterer(),
        devicesAPI: any DevicesAPI = NoDevicesAPI(),
        deviceIdentity: DeviceIdentity = DeviceIdentity(),
        sessionStartAPI: any SessionStartAPI = NoSessionStartAPI(),
        sessionReadingAPI: any SessionReadingAPI = NoSessionReadingAPI(),
        sessionCancelAPI: any SessionCancelAPI = NoSessionCancelAPI(),
        photoUploadAPI: any PhotoUploadAPI = NoPhotoUploadAPI(),
        backgroundUploader: any BackgroundUploader = NoBackgroundUploader(),
        photoRootDirectory: URL? = nil,
        reviewAPI: any ReviewAPI = NoReviewAPI(),
        reviewSentencesAPI: any ReviewSentencesAPI = NoReviewSentencesAPI(),
        reviewSaveAPI: any ReviewSaveAPI = NoReviewSaveAPI(),
        reviewRecommendAPI: any ReviewRecommendAPI = NoReviewRecommendAPI(),
        settingsAPI: any SettingsAPI = NoSettingsAPI(),
        deviceUnregisterAPI: any DeviceUnregisterAPI = NoDeviceUnregisterAPI(),
        accountDeleteAPI: any AccountDeleteAPI = NoAccountDeleteAPI(),
        actionSuggestionAPI: any ActionSuggestionAPI = NoActionSuggestionAPI(),
        sessionSummaryAPI: any SessionSummaryAPI = NoSessionSummaryAPI(),
        statsAPI: any StatsAPI = NoStatsAPI(),
        launchClock: any Clock<Duration> = ContinuousClock()
    ) {
        self.launchClock = launchClock
        self.actionSuggestionAPI = actionSuggestionAPI
        self.sessionSummaryAPI = sessionSummaryAPI
        self.statsAPI = statsAPI
        self.accountDeleteAPI = accountDeleteAPI
        self.settingsAPI = settingsAPI
        self.deviceUnregisterAPI = deviceUnregisterAPI
        self.sessionReadingAPI = sessionReadingAPI
        self.sessionCancelAPI = sessionCancelAPI
        self.reviewAPI = reviewAPI
        self.reviewSentencesAPI = reviewSentencesAPI
        self.reviewSaveAPI = reviewSaveAPI
        self.reviewRecommendAPI = reviewRecommendAPI
        self.photoUploadAPI = photoUploadAPI
        self.backgroundUploader = backgroundUploader
        self.photoRootDirectory = photoRootDirectory
        self.appVersion = appVersion
        self.tokenStore = tokenStore
        self.appConfigAPI = appConfigAPI
        self.meAPI = meAPI
        self.configStore = configStore
        self.urlOpener = urlOpener
        self.agreementAPI = agreementAPI
        self.libraryCache = libraryCache
        self.libraryAPI = libraryAPI
        self.booksAPI = booksAPI
        self.bookAddAPI = bookAddAPI
        self.bookSearchService = bookSearchAPI
        self.highlightsAPI = highlightsAPI
        self.allBooksAPI = allBooksAPI
        self.highlightDetailAPI = highlightDetailAPI
        self.highlightEditAPI = highlightEditAPI
        self.dataStore = DataStore(
            highlightsAPI: highlightsAPI, highlightDetailAPI: highlightDetailAPI, highlightEditAPI: highlightEditAPI,
            booksAPI: booksAPI, allBooksAPI: allBooksAPI, bookDetailAPI: bookDetailAPI, bookEditAPI: bookEditAPI,
            actionsAPI: actionsAPI, highlightFeelingAPI: highlightFeelingAPI)
        self.actionsAPI = actionsAPI
        self.bookDetailAPI = bookDetailAPI
        self.bookEditAPI = bookEditAPI
        self.sessionStartAPI = sessionStartAPI
        self.photoLoader = PhotoImageLoader(photosAPI: photosAPI, fetcher: imageFetcher)
        self.photosAPI = photosAPI
        self.pushRegistrar = PushRegistrar(
            authorizer: notificationAuthorizer,
            registerer: remoteRegisterer,
            devicesAPI: devicesAPI,
            deviceIdentity: deviceIdentity,
            appVersion: appVersion
        )
        self.authAPI = authAPI
        self.appleSignIn = appleSignIn
        self.notificationAuthorizer = notificationAuthorizer
    }

    /// 앱을 열 때와 "다시 해 보기"에 부른다.
    func start() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        state = .launching
        let config: AppConfig
        do {
            config = try await LaunchTimeout.run(clock: launchClock) { [appConfigAPI] in
                try await appConfigAPI.appConfig()
            }
            configStore.saveConfig(config)
        } catch {
            guard let stored = configStore.loadConfig() else {
                failLaunch(error)
                return
            }
            config = stored
        }
        self.config = config
        if AppVersion.isBelow(appVersion, minimum: config.minSupportedVersion) {
            state = .updateRequired
            return
        }
        guard tokenStore.load() != nil else {
            state = .signIn
            return
        }
        await routeSignedIn(config: config)
    }

    /// S01 "Apple로 계속하기". 로그인한 뒤 약관 확인 또는 탭으로 간다.
    ///
    /// 로그인이나 로그아웃이 도는 중이면 아무것도 하지 않는다.
    /// - Throws: Apple 창의 오류(취소 포함) 또는 `APIError`. 상태는 `.signIn`에 남는다.
    func signIn() async throws {
        guard !isAuthenticating, state == .signIn else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        let credential = try await appleSignIn.credential()
        try await authAPI.login(apple: credential)
        guard let config else {
            await start()
            return
        }
        await routeSignedIn(config: config)
    }

    #if DEBUG
        /// 개발용 로그인(Debug 빌드만). Apple 로그인 없이 `name` 계정으로 들어간다. 서버에서 `AUTH_DEV_LOGIN=true`여야 한다.
        func signInForDevelopment(name: String) async throws {
            guard !isAuthenticating, state == .signIn else { return }
            isAuthenticating = true
            defer { isAuthenticating = false }
            try await authAPI.login(dev: name)
            guard let config else {
                await start()
                return
            }
            await routeSignedIn(config: config)
        }
    #endif

    /// 약관 화면 "시작하기". 지금 `/app-config` 버전으로 확인한다.
    ///
    /// 200이면 탭으로 간다. 422(버전이 바뀜)면 `/app-config`를 다시 받아 버전을 바꾸고 약관 화면에 남는다.
    /// 저절로 다시 보내지 않는다.
    /// - Throws: 422면 다시 받은 뒤 `AgreementError.versionChanged`, 다시 받기에 실패하거나 그 밖이면 `APIError`
    func confirmAgreements() async throws {
        guard state == .agreement, let config else { return }
        do {
            try await agreementAPI.confirmAgreements(config.agreements)
        } catch APIError.server(status: 422, _, _) {
            let fresh: AppConfig
            do {
                fresh = try await appConfigAPI.appConfig()
            } catch {
                throw APIError.from(error)
            }
            configStore.saveConfig(fresh)
            self.config = fresh
            throw AgreementError.versionChanged
        }
        configStore.saveConfirmedAgreements(config.agreements)
        enter(.main)
    }

    /// 로그아웃(SET-04). 로그인이나 로그아웃이 도는 중이면 아무것도 하지 않는다(`.ignored`).
    ///
    /// 안 올라간 사진이 있으면 서버를 부르지 않고 `.blocked`(막기는 여기 하나).
    /// 그 밖에는 이 기기 해제 → 원격 알림 해제 → `POST /auth/logout` → 정리. 해제가 실패해도 이어 간다.
    @discardableResult
    func logout() async -> LogoutResult {
        guard !isAuthenticating else { return .ignored }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if let uploadQueue {
            let pending = await uploadQueue.pendingCount()
            if pending > 0 {
                return .blocked(count: pending)
            }
        }
        // 토큰을 지우기 전에 보낸다. 204·404·연결 실패·5xx 모두 다음으로.
        if let deviceId = pushRegistrar.savedDeviceId {
            let api = deviceUnregisterAPI
            _ = await Task { try await api.unregisterDevice(id: deviceId) }.result
        }
        // 해제가 서버에 닿지 않아도 이 기기에 문장 미리보기 푸시가 오지 않게. (위험: 데이터노출)
        pushRegistrar.unregisterRemote()
        await authAPI.logout()
        // 사용자가 한 로그아웃은 그 사용자 사진 폴더를 지운다.
        // 서버를 기다리는 동안 새 사진이 들어왔으면 올라간 것만 지우고 남긴다(다시 로그인하면 이어 올린다).
        if let uploadQueue {
            if await uploadQueue.pendingCount() > 0 {
                await uploadQueue.removeUploaded()
            } else {
                await uploadQueue.removeAll()
            }
        }
        clearSignedInData()
        if state != .updateRequired {
            state = .signIn
        }
        return .done
    }

    /// 계정 삭제 202 또는 `loggedOut` 뒤(SET-05). 서버를 더 부르지 않는다.
    ///
    /// `POST /auth/logout`과 기기 해제는 보내지 않는다(서버가 이미 지웠다).
    /// `queue`는 삭제를 시작할 때의 큐. 그사이 `loggedOut` 이벤트가 큐를 내려도 그 사용자 사진을 지운다. (위험: 작업유실·데이터노출)
    func finishAccountDeletion(queue: UploadQueue? = nil) async {
        accountDeleteAPI.discardTokens()
        pushRegistrar.unregisterRemote()
        if let queue = queue ?? uploadQueue {
            await queue.removeAll()
        }
        clearSignedInData()
        if state != .updateRequired {
            state = .signIn
        }
    }

    /// 화면 밖에서 온 인증 변화.
    func handle(_ event: AuthEvent) {
        switch event {
        case .loggedOut:
            // 토큰이 없어 기기 해제는 못 하지만 이 기기의 푸시는 끈다. (위험: 데이터노출)
            pushRegistrar.unregisterRemote()
            // 토큰이 끊긴 것. 올라간 캐시만 지우고 안 올라간 사진은 같은 사용자가 다시 로그인하면 이어 올린다(R3).
            if let queue = uploadQueue {
                Task { await queue.removeUploaded() }
            }
            clearSignedInData()
            // S19는 로그인과 상관없이 그대로 둔다.
            if state != .updateRequired {
                state = .signIn
            }
        }
    }

    // MARK: 푸시

    /// `didRegisterForRemoteNotificationsWithDeviceToken`.
    func didRegisterForRemoteNotifications(deviceToken: Data) async {
        await pushRegistrar.didRegister(deviceToken: deviceToken)
    }

    /// `didFailToRegisterForRemoteNotificationsWithError`. 무시한다.
    func didFailToRegisterForRemoteNotifications() {
        pushRegistrar.didFailToRegister()
    }

    // MARK: 복습 카드

    /// 푸시·서재가 복습 카드를 연다. `.main`이 아니면 미뤄 둔다.
    func openReviewCard(highlightId: String, reviewId: String?) {
        let route = ReviewCardRoute(highlightId: highlightId, reviewId: reviewId)
        switch state {
        case .main:
            break
        case .launching, .agreement, .launchFailed:
            // 로그인한 사용자의 시작 분기 중. `.main`이 되면 연다.
            pendingReviewCard = route
            return
        case .signIn, .updateRequired:
            // 로그인 전에 누른 푸시는 두지 않는다. 다음 계정이 앞 계정 문장을 부르지 않게. (위험: 권한)
            return
        }
        pendingReviewCard = nil
        show(route)
    }

    /// 알림 누르기(`didReceive`). `hl_`가 아닌 값은 무시한다. (위험: 권한)
    func handleNotificationTap(userInfo: [AnyHashable: Any]) {
        guard let route = ReviewCardRoute(userInfo: userInfo) else { return }
        openReviewCard(highlightId: route.highlightId, reviewId: route.reviewId)
    }

    /// 세션 화면을 띄운다. 이미 떠 있으면 무시한다.
    func presentSession(_ route: SessionRoute) {
        guard presentedSession == nil else { return }
        actionAsksFirst = false
        presentedSession = route
    }

    /// 세션 화면 안에서 경로를 바꾼다(독서 끝 → 되짚어 보기 등). 떠 있지 않으면 무시한다.
    func routeSession(_ route: SessionRoute) {
        guard let current = presentedSession else { return }
        if case .review = current, case .action = route { actionAsksFirst = true }
        presentedSession = route
    }

    /// 세션 화면을 닫는다.
    func dismissSession() {
        presentedSession = nil
    }

    /// 세션 화면을 닫고, 문구가 있으면 서재에 띄운다.
    func closeSession(notice: String?) {
        presentedSession = nil
        libraryNotice = notice
    }

    func clearLibraryNotice() {
        libraryNotice = nil
    }

    /// 카드의 "확인"과 닫기. 홈으로 돌아간다.
    func closeReviewCard() {
        reviewCard = nil
        selectedTab = .home
    }

    private func show(_ route: ReviewCardRoute) {
        let card = ReviewCardModel(
            highlightId: route.highlightId,
            reviewId: route.reviewId,
            store: dataStore,
            onClose: { [weak self] in self?.closeReviewCard() }
        )
        reviewCard = card
        Task { await card.load() }
    }

    private func stateDidChange(from old: AppState) {
        pushRegistrar.isMain = state == .main
        if state == .main, old != .main {
            // `.main`이 될 때마다 원격 등록(RVW-01).
            let pushRegistrar = pushRegistrar
            Task { await pushRegistrar.enteredMain() }
        }
        switch state {
        case .signIn:
            // 다음 계정이 앞 계정 문장을 보지 않는다.
            pendingReviewCard = nil
            reviewCard = nil
            presentedSession = nil
        case .main where old != .main:
            if let route = pendingReviewCard {
                pendingReviewCard = nil
                show(route)
            }
        default:
            break
        }
    }

    // MARK: 업로드 큐

    /// 사용자가 바뀌면 그 사용자 폴더의 큐로 바꾼다. 앞 사용자 폴더는 읽지 않는다.
    private func userDidChange() {
        guard uploadQueueUserID != userID || uploadQueue == nil else { return }
        if let old = uploadQueue {
            Task { await old.stop() }
        }
        guard let userID, let photoRootDirectory else {
            uploadQueue = nil
            uploadQueueUserID = nil
            return
        }
        uploadQueueUserID = userID
        let queue = UploadQueue(
            rootDirectory: photoRootDirectory,
            userId: userID,
            api: photoUploadAPI,
            uploader: backgroundUploader,
            ocr: ClientOcrMaker(recognizer: VisionTextRecognizer())
        )
        uploadQueue = queue
        let early = unreportedUploads
        unreportedUploads = []
        Task {
            for event in early {
                await queue.uploadFinished(key: event.key, succeeded: event.succeeded)
            }
            await queue.trigger()
        }
    }
    /// 큐가 생기기 전에 온 PUT 끝 알림(시스템이 앱을 깨운 직후). 큐를 만들면 넘긴다.
    @ObservationIgnored private var unreportedUploads: [(key: String, succeeded: Bool)] = []
    @ObservationIgnored private var uploadQueueUserID: String?

    /// 앞으로 옴, 연결 복구. 큐를 한 번 돌린다.
    func triggerUploads() {
        guard let uploadQueue else { return }
        let days = config?.localPhotoCacheDays
        let megabytes = config?.localPhotoCacheMB
        Task {
            if let days, let megabytes {
                await uploadQueue.pruneCache(maxAgeDays: days, maxMegabytes: megabytes)
            }
            await uploadQueue.trigger()
        }
    }

    /// 백그라운드 PUT의 끝(`BackgroundURLSessionUploader`).
    func uploadFinished(key: String, succeeded: Bool) async {
        guard let uploadQueue else {
            unreportedUploads.append((key, succeeded))
            return
        }
        await uploadQueue.uploadFinished(key: key, succeeded: succeeded)
    }

    /// S19 "앱 스토어에서 업데이트".
    func openAppStore() {
        guard let url = AppLinks.url(forInfoKey: "AppStoreURL") else { return }
        urlOpener.open(url)
    }

    /// 로그아웃 때 기기에서 지우는 것.
    private func clearSignedInData() {
        pendingReviewCard = nil
        reviewCard = nil
        configStore.clearConfirmedAgreements()
        configStore.clearUserID()
        userID = nil
        libraryCache.clear()
        photoLoader.clear()
        dataStore.clear()
    }

    /// 로그인한 사용자를 약관 확인 또는 탭으로 보낸다.
    private func routeSignedIn(config: AppConfig) async {
        do {
            let me = try await LaunchTimeout.run(clock: launchClock) { [meAPI] in
                try await meAPI.me()
            }
            if configStore.loadUserID() != me.id {
                // 앞 사용자의 정리가 빠졌어도(강제 종료 등) 그 문장 본문을 남기지 않는다.
                libraryCache.clear()
                photoLoader.clear()
                dataStore.clear()
            }
            userID = me.id
            configStore.saveUserID(me.id)
            if let agreements = me.agreements {
                configStore.saveConfirmedAgreements(agreements)
            } else {
                configStore.clearConfirmedAgreements()
            }
            enter(me.agreements == config.agreements ? .main : .agreement)
        } catch APIError.loggedOut {
            state = .signIn
        } catch APIError.network {
            // 이미 지금 버전을 확인한 사용자만 오프라인 서재로 간다.
            userID = configStore.loadUserID()
            if configStore.loadConfirmedAgreements() == config.agreements {
                enter(.main)
            } else {
                isLaunchFailedOffline = true
                enter(.launchFailed)
            }
        } catch {
            failLaunch(error)
        }
    }

    /// 시작 실패. 연결 실패(시간 초과 포함)인지 적어 두어 시작 실패 화면이 연결 문구를 보이게 한다(SEO-230).
    private func failLaunch(_ error: any Error) {
        if case APIError.network = error {
            isLaunchFailedOffline = true
        } else {
            isLaunchFailedOffline = false
        }
        state = .launchFailed
    }

    private func enter(_ next: AppState) {
        // `GET /me`를 기다리는 동안 로그아웃됐으면 덮지 않는다.
        guard tokenStore.load() != nil else {
            state = .signIn
            return
        }
        if next == .main, state != .main {
            selectedTab = .home
        }
        state = next
    }
}

/// `AppModel.logout()`의 결과.
enum LogoutResult: Equatable {
    case done
    /// 안 올라간 사진이 있어 멈췄다.
    case blocked(count: Int)
    /// 로그인이나 로그아웃이 이미 도는 중이다.
    case ignored
}

enum AgreementError: Error {
    /// 확인하는 동안 약관 버전이 바뀌었다. 새 버전을 받아 두었다.
    case versionChanged
}

/// 약관 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoAgreementAPI: AgreementAPI {
    func confirmAgreements(_ agreements: Agreements) async throws {
        throw APIError.unexpected(status: 0)
    }
}

/// 서재 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoLibraryAPI: LibraryAPI {
    func library() async throws -> Library {
        throw APIError.unexpected(status: 0)
    }
}

/// 로그인 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoAuthAPI: AuthAPI {
    func login(apple credential: AppleCredential) async throws {
        throw APIError.unexpected(status: 0)
    }

    func logout() async {}
}

// MARK: 설정

extension AppModel {
    /// 설정(S17) 화면 모델.
    func makeSettingsModel() -> SettingsModel {
        SettingsModel(
            meAPI: meAPI,
            urlOpener: urlOpener,
            settingsAPI: settingsAPI,
            notificationAuthorizer: notificationAuthorizer,
            registerPush: { [pushRegistrar] in pushRegistrar.registerAfterPermission() },
            reviewTimeStepMinutes: config?.reviewTimeStepMinutes,
            logout: { [weak self] in await self?.logout() ?? .ignored }
        )
    }

    /// 기록 탭 화면 모델.
    func makeStatsModel() -> StatsModel {
        StatsModel(api: statsAPI)
    }

    /// 계정 삭제 사유 화면 모델.
    func makeAccountDeleteModel() -> AccountDeleteModel {
        let queue = uploadQueue
        return AccountDeleteModel(
            accountDeleteAPI: accountDeleteAPI,
            pendingPhotoCount: { await queue?.pendingCount() ?? 0 },
            otherTextMaxLength: config?.deletionReasonMaxLength,
            onDeleted: { [weak self] in await self?.finishAccountDeletion(queue: queue) }
        )
    }
}

/// 계정 삭제 API가 없는 자리(미리 보기, 다른 테스트).
struct NoAccountDeleteAPI: AccountDeleteAPI {
    func deleteAccount(reason: DeletionReason?) async throws {
        throw APIError.unexpected(status: 0)
    }

    func discardTokens() {}
}
