#if DEBUG
    import APIClient
    import DesignSystem
    import Foundation
    import SwiftUI

    /// `Screen` 하나를 로그인 없이 가짜 데이터로 여는 것. 가짜는 테스트와 같이 쓰는 `DebugOnly/Fakes/`의 것이다.
    /// `ScreenState`로 같은 화면을 다른 가짜 데이터로 연다(`-screen review -state lowOcr`).
    @MainActor
    final class ScreenLaunch {
        /// 화면 맨 아래에 그릴 것.
        enum Content: Equatable {
            /// 앱 루트(`RootView`). 시작 분기, 탭, 시트, 세션 화면.
            case root
            /// 컴포넌트 보기.
            case gallery
            /// 스택 하나에 띄운 탭 안 화면.
            case route(AppRoute)
            /// 앱 루트 위에 띄운 시트(책 추가, 책 고르기, 가이드, 책 거르기).
            case sheet(Screen)
            /// 화면 하나만 그린 것(촬영, 오픈소스 라이선스, 인생문장 순간의 울림 장).
            case alone(Screen)

            var route: AppRoute? {
                if case .route(let route) = self { route } else { nil }
            }
        }

        /// 해보기 제안과 완료 요약이 여는 세션.
        static let sessionId = ActionSuggestFixtures.sessionId

        let screen: Screen
        let state: ScreenState
        let appModel: AppModel
        let content: Content
        /// `.actions` + `.deletedToast`의 해보기 탭 모델. 실제 `MainTabView`가 이 모델로 해보기 탭을 그린다.
        private(set) var actionListModel: ActionListModel?
        /// 업로드 큐를 쓰는 상태(올리는 중, 사진 한도)의 사진 폴더. 나머지는 지금처럼 큐 없이 연다.
        private let photoRoot: URL?
        /// `.photoLimit`의 사진 등록. `sendPhotoLimit()` 전까지 응답하지 않는다.
        private let photoLimitAPI: ScreenPhotoLimitUploadAPI?

        init(_ screen: Screen, state: ScreenState = .standard) {
            self.screen = screen
            self.state = state
            self.content = Self.content(for: screen, state: state)
            let photoRoot =
                state == .uploading || state == .photoLimit || (screen == .review && state == .capturePicked)
                ? ScreenStateFixtures.photoRoot("\(screen.rawValue)-\(state.rawValue)") : nil
            self.photoRoot = photoRoot
            let photoLimitAPI = state == .photoLimit ? ScreenPhotoLimitUploadAPI() : nil
            self.photoLimitAPI = photoLimitAPI
            self.appModel = Self.makeAppModel(
                for: screen, state: state, photoRoot: photoRoot, photoUploadAPI: photoLimitAPI)
            if screen == .actions, state == .deletedToast || state == .deleteFailed {
                // 띠를 저절로 숨기지 않게 잠든 채 깨지 않는 시계를 쓴다(VoiceOver의 "닫기" 단추 없이).
                actionListModel = ActionListModel(store: appModel.dataStore, clock: ScreenHeldClock())
            }
        }

        /// 시작 분기를 돌리고, 그 화면까지 간다. 시작 중 화면은 시작 분기를 돌리지 않고 그대로 둔다.
        func open() async {
            guard screen != .launching else { return }
            // 큐는 시작 분기에서 폴더를 읽어 만들어진다. 그 전에 사진을 넣어 둔다.
            if let photoRoot, state == .capturePicked {
                await CapturePickScreenFixtures.seedPicks(root: photoRoot, sessionId: Self.sessionId)
            } else if let photoRoot {
                await ScreenStateFixtures.enqueuePhotos(
                    root: photoRoot, sessionId: Self.sessionId, count: state == .uploading ? 2 : 1,
                    firstShotOrder: state == .uploading ? 2 : 3)
            }
            if state == .coverPicture { ScreenStateFixtures.preloadCoverPicture() }
            await appModel.start()
            switch screen {
            case .highlights:
                appModel.selectedTab = .highlights
            case .shelf:
                appModel.selectedTab = .library
            case .actions:
                appModel.selectedTab = .actions
            case .stats:
                appModel.selectedTab = .stats
            case .reviewCard:
                appModel.openReviewCard(highlightId: "hl_1", reviewId: "rvw_1")
            case .actionSuggest:
                appModel.presentSession(.action(sessionId: Self.sessionId))
            case .summary:
                appModel.presentSession(.summary(sessionId: Self.sessionId))
            case .reading:
                appModel.presentSession(.reading(sessionId: Self.sessionId))
            case .review:
                appModel.presentSession(.review(sessionId: Self.sessionId))
            case .bookFilter:
                appModel.selectedTab = .highlights
            case .gallery, .signIn, .agreement, .updateRequired, .launchFailed, .library, .book, .highlight, .action,
                .settings, .accountDelete, .capture, .bookAdd, .bookPicker, .guide, .openSourceLicenses, .launching:
                break
            }
            await openState()
        }

        /// 상태가 화면 안의 동작으로 보이는 것(띠, 안내)은 그 동작까지 한다.
        private func openState() async {
            switch state {
            case .deletedToast, .deleteFailed:
                // 목록을 받고 첫 해보기를 지운다. `deleteFailed`면 가짜가 500을 내어 실패 띠가 뜬다(SEO-230). 실제 탭이 다시 불러오면 지운 줄이 빠진 쪽을 받는다.
                guard let actionListModel else { return }
                await actionListModel.appear()
                await actionListModel.delete(id: "act_1")
            case .duplicate:
                await showDuplicate()
            case .searchEmpty:
                showSearchEmpty()
            case .starting:
                // 첫 쪽의 첫 책을 누른 것처럼 시작한다. 가짜가 끝내지 않아 그 줄에 돌림표가 남는다.
                let bookId = MySentencesFixtures.books.items[0].id
                Task { [bookPickerModel] in await bookPickerModel.start(bookId: bookId) }
            case .standard, .mixedDigesting, .lowOcr, .uploading, .allDigesting, .recommendButton,
                .recommendButtonAuto, .capturePicked, .noMarks, .pickRow, .pickFinding, .pickChoosing,
                .pickUnreadable, .empty, .failed, .photoLimit,
                .morePending, .finishedBook, .notFound, .highlightsFailed, .cancelFailed, .loadingMore,
                .deleting, .adding, .sessionLoading, .noSentences, .withFeeling, .editing, .wrap, .fullFlow,
                .firstEntry, .coverPicture, .share, .shareS1, .shareS2, .shareS3, .shareS4, .shareS5, .shareS6:
                break
            }
        }

        /// `.adding`: 책 추가에 제목을 넣고 "추가하고 독서 시작"을 누른다. 가짜가 끝내지 않아 버튼에 돌림표가 남는다.
        func showAdding() {
            bookAddModel.title = SessionScreenFixtures.bookTitle
            Task { [bookAddModel] in await bookAddModel.add() }
        }

        /// `.searchEmpty`: 책 거르기 "책 제목 찾기"에 없는 제목을 넣는다.
        func showSearchEmpty() {
            bookFilterModel.bookSearchText = "찾는 책 없음"
        }

        /// `.duplicate`: 책 추가에 제목을 넣고 "추가"를 누른다. 칸 아래 같은 책 안내가 보인다.
        /// 시트가 뜨며 제목 칸에 포커스가 가면 안내가 지워져, 시트가 뜬 뒤 한 번 더 부른다.
        func showDuplicate() async {
            bookAddModel.title = SessionScreenFixtures.bookTitle
            await bookAddModel.add()
        }

        /// `.photoLimit`: 큐에 넣어 둔 사진의 등록 응답(409 `PHOTO_LIMIT_REACHED`)을 보낸다.
        /// 독서 중 화면이 큐를 듣기 시작한 뒤에 불러야 알림창이 뜬다.
        func sendPhotoLimit() {
            photoLimitAPI?.release()
        }

        /// 시트와 촬영 화면이 쓰는 모델. 화면이 한 번 만들어 계속 쓴다.
        private(set) lazy var captureModel = makeCaptureModel()
        private(set) lazy var bookAddModel = makeBookAddModel()
        private(set) lazy var bookPickerModel = makeBookPickerModel()
        private(set) lazy var bookFilterModel = makeBookFilterModel()

        /// 촬영에서 찍은 직후 고르기를 보이는 상태.
        var isPickState: Bool {
            screen == .capture && [.pickRow, .pickFinding, .pickChoosing, .pickUnreadable, .noMarks].contains(state)
        }

        /// 고르기 상태: 셔터를 누른 것처럼 확인 카드를 띄우고, 시트 상태면 "이 쪽 문장 고르기"를 누른다.
        func openPickState() async {
            guard isPickState else { return }
            let model = captureModel
            await model.onAppear()
            await model.shutter(Data())
            guard state != .pickRow else { return }
            await model.pickSentences()
        }

        /// 촬영(보통 모드). 사진 큐 없이 연다. 고르기 상태는 카메라 없이 확인 카드와 시트를 보이게 가짜를 넣는다.
        func makeCaptureModel() -> CaptureModel {
            guard isPickState else { return makePlainCaptureModel() }
            let photosAPI = ScreenPhotosAPI()
            let services = CapturePickServices(
                reviewAPI: ScreenReviewAPI(
                    review: CapturePickScreenFixtures.review(sessionId: Self.sessionId, state: state)),
                sentencesAPI: ScreenReviewSentencesAPI(
                    sentences: state == .noMarks
                        ? CapturePickScreenFixtures.unmarkedSentences : SessionScreenFixtures.sentences),
                recommendAPI: NoReviewRecommendAPI(),
                photosAPI: photosAPI,
                imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: ScreenImageFetcher()),
                store: ScreenCapturePickStore())
            return CaptureModel(
                sessionId: Self.sessionId,
                bookTitle: SessionScreenFixtures.bookTitle,
                camera: ScreenCameraAccess(),
                processor: ScreenPhotoProcessor(),
                photoLibrary: NoPhotoLibrary(),
                uploadQueue: nil,
                config: { [appModel] in appModel.config },
                photoCount: { 2 },
                openURL: { _ in },
                triggerUploads: {},
                onConfirmed: {},
                onClose: {},
                onEndReading: {},
                pickServices: services,
                keepsCameraSetup: true
            )
        }

        private func makePlainCaptureModel() -> CaptureModel {
            CaptureModel(
                sessionId: Self.sessionId,
                bookTitle: SessionScreenFixtures.bookTitle,
                camera: state == .sessionLoading ? ScreenHeldCameraAccess() : ScreenCameraAccess(),
                processor: PhotoProcessor(detector: VisionDocumentDetector()),
                photoLibrary: NoPhotoLibrary(),
                uploadQueue: nil,
                config: { [appModel] in appModel.config },
                photoCount: { 0 },
                openURL: { _ in },
                triggerUploads: {},
                onConfirmed: {},
                onClose: {},
                onEndReading: {}
            )
        }

        /// 책 추가(서재의 "책 추가").
        func makeBookAddModel() -> BookAddModel {
            BookAddModel(
                bookAddAPI: appModel.bookAddAPI,
                titleMaxLength: appModel.config?.bookTitleMaxLength,
                authorMaxLength: appModel.config?.bookAuthorMaxLength
            )
        }

        /// 책 고르기(서재의 "독서 시작").
        func makeBookPickerModel() -> BookPickerModel {
            BookPickerModel(
                store: appModel.dataStore,
                sessionStartAPI: appModel.sessionStartAPI,
                finishedBookCount: SessionScreenFixtures.finishedBooks.items.count
            )
        }

        /// 책 거르기(문장 탭의 책 칩).
        func makeBookFilterModel() -> MySentencesModel {
            MySentencesModel(store: appModel.dataStore)
        }

        private static func content(for screen: Screen, state: ScreenState) -> Content {
            switch screen {
            case .gallery: .gallery
            case .book: .route(.book("bk_1"))
            case .highlight: .route(.highlight("hl_1"))
            case .action: .route(.action("act_1"))
            case .settings: .route(.settings)
            case .accountDelete: .route(.accountDelete)
            case .bookAdd, .bookPicker, .guide, .bookFilter: .sheet(screen)
            case .capture, .openSourceLicenses: .alone(screen)
            case .signIn, .agreement, .updateRequired, .launchFailed, .library, .shelf, .highlights, .actions, .stats,
                .reviewCard,
                .actionSuggest, .summary, .reading, .review, .launching:
                .root
            }
        }

        /// 기록 탭 가짜. 기본은 11월(지난달 10월은 빈 달), `empty`는 빈 이번 달, `failed`는 못 받음.
        private static func screenStatsAPI(state: ScreenState) -> FakeStatsAPI {
            switch state {
            case .empty:
                FakeStatsAPI(
                    current: "2026-11",
                    months: [
                        "2026-11": .success(StatsFixtures.empty(month: "2026-11", daysInMonth: 30, nextMonth: nil))
                    ])
            case .failed:
                FakeStatsAPI(current: "2026-11", months: [:])
            default:
                FakeStatsAPI(
                    current: "2026-11",
                    months: [
                        "2026-11": .success(StatsFixtures.november()), "2026-10": .success(StatsFixtures.empty()),
                    ])
            }
        }

        private static func makeAppModel(
            for screen: Screen, state: ScreenState, photoRoot: URL?, photoUploadAPI: (any PhotoUploadAPI)?
        ) -> AppModel {
            // 화면·상태마다 따로 둔다. 앞 실행이 남긴 설정·서재 캐시가 시작 분기를 바꾸지 않게 지우고 시작한다.
            let suiteName = "com.chaekmeokja.screen.\(screen.rawValue).\(state.rawValue)"
            UserDefaults().removePersistentDomain(forName: suiteName)
            let defaults = UserDefaults(suiteName: suiteName) ?? .standard
            let cacheDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent("screen-\(screen.rawValue)-\(state.rawValue)", isDirectory: true)
            try? FileManager.default.removeItem(at: cacheDirectory)

            let config = ActionSuggestFixtures.config()
            let appConfigAPI: FakeAppConfigAPI =
                switch screen {
                case .launchFailed:
                    // 기본은 연결 실패, `-state failed`는 500(SEO-230).
                    FakeAppConfigAPI(.failure(state == .failed ? ScreenFailure.server : LaunchFixtures.offline))
                case .updateRequired:
                    FakeAppConfigAPI(
                        .success(
                            AppConfig(
                                minSupportedVersion: "99.0.0", agreements: LaunchFixtures.currentAgreements,
                                bookTitleMaxLength: 100, bookAuthorMaxLength: 100)))
                default:
                    FakeAppConfigAPI(.success(config))
                }
            let agreements = screen == .agreement || state == .firstEntry ? nil : LaunchFixtures.currentAgreements
            let tokens = screen == .signIn ? nil : LaunchFixtures.tokens
            let tokenStore = InMemoryTokenStore(tokens: tokens)

            let todos = ActionListFixtures.todos(from: 1, count: 3)
            let dones = ActionListFixtures.dones(from: 1, count: 2)
            // 이어 받기는 첫 쪽 끝 줄이 화면에 보여야 다음 쪽을 부른다. 줄을 줄인다.
            let highlights = MySentencesFixtures.highlights(from: 1, count: state == .loadingMore ? 3 : 8)

            let library: Result<Library, APIError> =
                switch state {
                case .empty, .firstEntry: .success(LibraryFixtures.empty(readingBookTotal: 0))
                case .failed where screen == .library: .failure(LibraryFixtures.offline)
                case .morePending: .success(ScreenStateFixtures.morePendingLibrary)
                default: .success(LibraryFixtures.full())
                }
            let review: SessionReview =
                switch state {
                case .mixedDigesting: ScreenStateFixtures.review(sessionId: sessionId, [.ready, .processing])
                case .lowOcr: ScreenStateFixtures.review(sessionId: sessionId, [.lowOcr, .ready])
                case .uploading: ScreenStateFixtures.review(sessionId: sessionId, [.ready])
                case .allDigesting: ScreenStateFixtures.review(sessionId: sessionId, [.processing, .queued])
                case .noMarks: CapturePickScreenFixtures.noMarksReview(sessionId: sessionId)
                default: SessionScreenFixtures.review(sessionId: sessionId)
                }
            // AI 추천을 버튼으로 받는 상태는 조회와 받기와 문장이 한 가짜 서버를 본다.
            let recommendServer: ScreenRecommendServer? =
                switch state {
                case .recommendButton: ScreenRecommendServer()
                case .recommendButtonAuto: ScreenRecommendServer(autoAfter: 3)
                default: nil
                }
            // 지운 뒤 다시 불러오면 지운 해보기가 빠진 첫 쪽을 준다.
            var todoPages: [Result<ActionPage, APIError>] = [
                .success(
                    ActionListFixtures.page(
                        todos, nextCursor: state == .loadingMore ? "c_more" : nil, todo: todos.count,
                        done: dones.count))
            ]
            if state == .deletedToast {
                todoPages.append(.success(ScreenStateFixtures.page(todos, removing: "act_1", done: dones.count)))
            }

            let booksAPI: any BooksAPI =
                if screen == .bookPicker && state == .failed {
                    ScreenFailingBooksAPI()
                } else if state == .loadingMore {
                    ScreenLoadingMoreBooksAPI(
                        reading: MySentencesFixtures.books, finished: SessionScreenFixtures.finishedBooks)
                } else if screen == .shelf && state == .empty {
                    ScreenBooksAPI(
                        reading: BookPage(items: [], nextCursor: nil), finished: BookPage(items: [], nextCursor: nil))
                } else {
                    ScreenBooksAPI(reading: MySentencesFixtures.books, finished: SessionScreenFixtures.finishedBooks)
                }
            let bookAddAPI: any BookAddAPI =
                switch state {
                case .duplicate: ScreenDuplicateBookAddAPI()
                case .adding: ScreenHeldBookAddAPI()
                default: NoBookAddAPI()
                }
            let accountDeleteAPI: any AccountDeleteAPI =
                switch state {
                case .deleteFailed: ScreenFailingAccountDeleteAPI()
                case .deleting: ScreenHeldAccountDeleteAPI()
                default: NoAccountDeleteAPI()
                }
            let sessionStartAPI: any SessionStartAPI =
                state == .starting ? ScreenHeldSessionStartAPI() : NoSessionStartAPI()

            let fakeActionsAPI = FakeActionsAPI(
                todo: todoPages,
                done: [.success(ActionListFixtures.page(dones, todo: todos.count, done: dones.count))],
                deletes: [state == .deleteFailed ? .failure(ScreenFailure.server) : .success(())],
                details: [
                    state == .notFound
                        ? .failure(ScreenFailure.notFound)
                        : .success(ActionListFixtures.todo("act_1", content: "하루 10분 쓰기"))
                ]
            )
            // 결산 장은 감상 저장을 받는 가짜로 상세를 답한다(SEO-285).
            let feelingServer: ScreenFeelingServer? =
                if state.usesWrapFixtures {
                    ScreenFeelingServer(SummaryWrapScreenFixtures.wrapDetails)
                } else {
                    nil
                }
            let actionsAPI: any ActionsAPI =
                state == .loadingMore ? ScreenLoadingMoreActionsAPI(base: fakeActionsAPI) : fakeActionsAPI
            return AppModel(
                appVersion: "1.0.0",
                tokenStore: tokenStore,
                appConfigAPI: appConfigAPI,
                meAPI: FakeMeAPI(.success(Me(id: LibraryFixtures.userA, agreements: agreements))),
                configStore: AppConfigStore(defaults: defaults),
                // 약관 페이지는 실제 앱처럼 앱 안 시트로 띄우고, 나머지 바깥 주소는 열지 않는다.
                urlOpener: InAppURLOpener.legalPages(system: FakeURLOpener(), presentInApp: SafariSheet.present),
                agreementAPI: state == .firstEntry ? ScreenAgreementAPI() : NoAgreementAPI(),
                libraryCache: LibraryCache(directory: cacheDirectory),
                libraryAPI: FakeLibraryAPI(library),
                booksAPI: booksAPI,
                bookAddAPI: bookAddAPI,
                highlightsAPI: state.usesWrapFixtures
                    ? FakeHighlightListAPI(.success(SummaryWrapScreenFixtures.wrapPage))
                    : FakeHighlightListAPI(
                        holdCursor: state == .loadingMore ? "c_more" : nil,
                        state == .highlightsFailed
                            ? .failure(LibraryFixtures.offline)
                            : .success(
                                MySentencesFixtures.page(highlights, nextCursor: state == .loadingMore ? "c_more" : nil)
                            )),
                allBooksAPI: FakeAllBooksAPI(.success(MySentencesFixtures.books)),
                highlightDetailAPI: feelingServer
                    ?? FakeHighlightDetailAPI(
                        detail: state == .notFound
                            ? .failure(ScreenFailure.notFound) : .success(ScreenStateFixtures.highlightDetail(state)),
                        similar: .success([
                            HighlightDetailFixtures.similar("hl_2", bookId: "bk_B", bookTitle: "데미안", page: 40)
                        ]),
                        // 서재·내 문장에서 어느 문장을 눌러도 상세가 열린다(SEO-256 QA).
                        answersRequestedID: true
                    ),
                highlightEditAPI: state == .deleteFailed ? ScreenFailingHighlightEditAPI() : NoHighlightEditAPI(),
                highlightFeelingAPI: feelingServer ?? NoHighlightFeelingAPI(),
                actionsAPI: actionsAPI,
                bookDetailAPI: FakeBookDetailAPI(
                    state == .notFound
                        ? .failure(ScreenFailure.notFound)
                        : state.shareStyle != nil
                            ? .success(FinishShareFixtures.book())
                            : .success(
                                ScreenStateFixtures.withCoverPicture(
                                    BookDetailFixtures.book(
                                        status: state == .finishedBook ? .finished : .reading,
                                        highlightCount: highlights.count, actionCount: todos.count,
                                        sessions: BookDetailFixtures.sessions(
                                            from: 1, count: state == .finishedBook ? 5 : 2)),
                                    state))
                ),
                bookEditAPI: state == .deleteFailed ? ScreenFailingBookEditAPI() : NoBookEditAPI(),
                // 첫 진입 흐름은 로그인이 늘 된다. Apple 창도 띄우지 않는다.
                authAPI: state == .firstEntry ? ScreenAuthAPI(tokenStore: tokenStore) : NoAuthAPI(),
                appleSignIn: state == .firstEntry
                    ? AppleSignIn(authorizer: ScreenAppleAuthorizer())
                    : AppleSignIn(authorizer: SystemAppleAuthorizer()),
                photosAPI: ScreenPhotosAPI(),
                imageFetcher: ScreenImageFetcher(),
                sessionStartAPI: sessionStartAPI,
                sessionReadingAPI: state == .sessionLoading
                    ? ScreenHeldSessionReadingAPI()
                    : ScreenSessionReadingAPI(session: SessionScreenFixtures.session(id: sessionId)),
                sessionCancelAPI: state == .cancelFailed ? ScreenFailingSessionCancelAPI() : NoSessionCancelAPI(),
                photoUploadAPI: photoUploadAPI ?? NoPhotoUploadAPI(),
                photoRootDirectory: photoRoot,
                reviewAPI: recommendServer ?? ScreenReviewAPI(review: review),
                reviewSentencesAPI: recommendServer
                    ?? ScreenReviewSentencesAPI(
                        sentences: state == .noMarks
                            ? CapturePickScreenFixtures.unmarkedSentences : SessionScreenFixtures.sentences),
                // 한 번에 흐름만 마치기를 받는다. 다른 상태는 지금처럼 마치기가 실패한다.
                reviewSaveAPI: state == .fullFlow ? ScreenReviewSaveAPI() : NoReviewSaveAPI(),
                reviewRecommendAPI: recommendServer ?? NoReviewRecommendAPI(),
                settingsAPI: FakeSettingsAPI(.success(SettingsChangeFixtures.settings(hidePreview: false))),
                accountDeleteAPI: accountDeleteAPI,
                actionSuggestionAPI: state == .sessionLoading
                    ? ScreenHeldActionSuggestionAPI()
                    : FakeActionSuggestionAPI(
                        suggestions: [.success(ActionSuggestFixtures.proposed())],
                        regenerate: [
                            .success(ActionSuggestFixtures.proposed(prefix: "다시 고른 해보기", regenerationsLeft: 1))
                        ],
                        finish: [
                            .success([ActionSuggestFixtures.savedAction(1), ActionSuggestFixtures.savedAction(2)])
                        ]),
                sessionSummaryAPI: FakeSessionSummaryAPI(
                    .success(
                        state.usesWrapFixtures
                            ? SummaryWrapScreenFixtures.wrapSummary
                            : state == .noSentences
                                ? ActionSuggestFixtures.summary(savedCount: 0)
                                : ActionSuggestFixtures.summary(actions: [
                                    ActionSuggestFixtures.savedAction(1), ActionSuggestFixtures.savedAction(2),
                                ]))
                ),
                statsAPI: screenStatsAPI(state: state)
            )
        }
    }

    /// `-screen`으로 연 앱 화면. 시작 분기가 끝나면 `ScreenLaunch.content`를 그린다.
    struct ScreenLaunchView: View {
        let launch: ScreenLaunch
        @State private var isOpen = false
        @State private var path: [AppRoute] = []
        @State private var isSheetPresented = true

        var body: some View {
            Group {
                if !isOpen {
                    ProgressView()
                } else {
                    switch launch.content {
                    case .root:
                        RootView()
                    case .gallery:
                        NavigationStack { ComponentGallery() }
                    case .route(let route):
                        NavigationStack(path: $path) {
                            AppRouteDestination(route: route).appRouteDestinations()
                        }
                        .appRouteEnvironment(path: $path)
                    case .sheet(let screen):
                        RootView()
                            .sheet(isPresented: $isSheetPresented) { sheet(screen) }
                    case .alone(let screen):
                        alone(screen)
                    }
                }
            }
            .environment(launch.appModel)
            .environment(launch.appModel.dataStore)
            .environment(\.screenActionListModel, launch.actionListModel)
            .environment(\.screenStartsEdit, launch.state == .editing)
            .environment(\.screenOpensShare, launch.state.shareStyle)
            .environment(\.screenMakesShare, launch.state.makesShare)
            .environment(
                \.screenRunsFailingAction,
                launch.screen != .actions
                    && (launch.state == .deleteFailed || launch.state == .cancelFailed || launch.state == .deleting)
            )
            .task {
                // 서재 위에 사용자 가이드 시트가 뜨지 않게 한다.
                GuideStore(defaults: .standard).markSeen()
                await launch.open()
                isOpen = true
                if launch.state == .photoLimit {
                    // 독서 중 화면이 뜨고 큐를 듣기 시작한 뒤 등록 응답을 보낸다.
                    try? await Task.sleep(for: .seconds(1.5))
                    launch.sendPhotoLimit()
                }
            }
        }

        @ViewBuilder
        private func sheet(_ screen: Screen) -> some View {
            switch screen {
            case .bookAdd:
                BookAddView(model: launch.bookAddModel)
                    .task {
                        if launch.state == .duplicate { await launch.showDuplicate() }
                        if launch.state == .adding { launch.showAdding() }
                    }
            case .bookPicker:
                BookPickerSheet(model: launch.bookPickerModel)
            case .guide:
                GuideSheet(isFirstTime: true)
            case .bookFilter:
                BookFilterSheet(model: launch.bookFilterModel)
                    .task {
                        await launch.bookFilterModel.openBookSheet()
                    }
            default:
                EmptyView()
            }
        }

        @ViewBuilder
        private func alone(_ screen: Screen) -> some View {
            switch screen {
            case .capture:
                CaptureView(model: launch.captureModel)
                    .task { await launch.openPickState() }
            case .openSourceLicenses:
                NavigationStack { OpenSourceLicensesView() }
            default:
                EmptyView()
            }
        }
    }

    extension EnvironmentValues {
        /// `ScreenLaunch.actionListModel`. 있으면 `MainTabView`가 해보기 탭을 이 모델로 그린다.
        @Entry var screenActionListModel: ActionListModel? = nil
        /// `-state deleteFailed`·`cancelFailed`(SEO-230). 참이면 화면이 받은 뒤 실패할 동작(지우기, 독서 취소)을 한 번 한다.
        @Entry var screenRunsFailingAction = false
        /// `-state editing`(SEO-233). 참이면 문장 상세가 받은 뒤 문장 고치기 시트를 연다.
        @Entry var screenStartsEdit = false
        /// `-state share`, `shareS1` 등. 있으면 결산이 뜬 뒤 그 시안으로 공유 시트를 연다.
        @Entry var screenOpensShare: FinishShareStyle? = nil
        /// `-state shareS1` 등. 참이면 공유 시트를 연 뒤 영상까지 만든다(iOS 공유 시트는 띄우지 않음).
        @Entry var screenMakesShare = false
    }

    extension View {
        /// `-state deleteFailed`·`cancelFailed`로 연 화면에서만, `isReady`가 참이 되면 `action`을 한 번 한다(SEO-230).
        /// 가짜 API가 500을 내어 화면 안 오류가 보인 채로 스크린샷을 찍는다. 그 밖의 상태와 Release에서는 아무것도 안 한다.
        func screenFailingAction(when isReady: Bool, _ action: @escaping @MainActor () async -> Void) -> some View {
            modifier(ScreenFailingAction(isReady: isReady, action: action))
        }
    }

    extension View {
        /// `-state editing`으로 연 화면에서만, `isReady`가 참이 되면 `action`(고치기 시트 열기)을 한 번 한다(SEO-233).
        func screenStartsEdit(when isReady: Bool, _ action: @escaping @MainActor () -> Void) -> some View {
            modifier(ScreenStartsEdit(isReady: isReady, action: action))
        }
    }

    private struct ScreenStartsEdit: ViewModifier {
        let isReady: Bool
        let action: @MainActor () -> Void
        @Environment(\.screenStartsEdit) private var startsEdit

        func body(content: Content) -> some View {
            content.task(id: isReady) {
                guard startsEdit, isReady else { return }
                action()
            }
        }
    }

    private struct ScreenFailingAction: ViewModifier {
        let isReady: Bool
        let action: @MainActor () async -> Void
        @Environment(\.screenRunsFailingAction) private var runsFailingAction

        func body(content: Content) -> some View {
            content.task(id: isReady) {
                guard runsFailingAction, isReady else { return }
                await action()
            }
        }
    }
#endif
