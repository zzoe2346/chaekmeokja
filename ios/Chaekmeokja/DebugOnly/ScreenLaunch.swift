#if DEBUG
    import APIClient
    import DesignSystem
    import Foundation
    import SwiftUI

    /// `Screen` 하나를 로그인 없이 가짜 데이터로 여는 것. 가짜는 테스트와 같이 쓰는 `DebugOnly/Fakes/`의 것이다.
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

            var route: AppRoute? {
                if case .route(let route) = self { route } else { nil }
            }
        }

        /// 해보기 제안과 완료 요약이 여는 세션.
        static let sessionId = ActionSuggestFixtures.sessionId

        let screen: Screen
        let appModel: AppModel
        let content: Content

        init(_ screen: Screen) {
            self.screen = screen
            self.content = Self.content(for: screen)
            self.appModel = Self.makeAppModel(for: screen)
        }

        /// 시작 분기를 돌리고, 그 화면까지 간다.
        func open() async {
            await appModel.start()
            switch screen {
            case .highlights:
                appModel.selectedTab = .highlights
            case .actions:
                appModel.selectedTab = .actions
            case .reviewCard:
                appModel.openReviewCard(highlightId: "hl_1", reviewId: "rvw_1")
            case .actionSuggest:
                appModel.presentSession(.action(sessionId: Self.sessionId))
            case .summary:
                appModel.presentSession(.summary(sessionId: Self.sessionId))
            case .gallery, .signIn, .agreement, .updateRequired, .launchFailed, .library, .book, .highlight, .action,
                .settings, .accountDelete:
                break
            }
        }

        private static func content(for screen: Screen) -> Content {
            switch screen {
            case .gallery: .gallery
            case .book: .route(.book("bk_1"))
            case .highlight: .route(.highlight("hl_1"))
            case .action: .route(.action("act_1"))
            case .settings: .route(.settings)
            case .accountDelete: .route(.accountDelete)
            case .signIn, .agreement, .updateRequired, .launchFailed, .library, .highlights, .actions, .reviewCard,
                .actionSuggest, .summary:
                .root
            }
        }

        private static func makeAppModel(for screen: Screen) -> AppModel {
            // 화면마다 따로 둔다. 앞 실행이 남긴 설정·서재 캐시가 시작 분기를 바꾸지 않게 지우고 시작한다.
            let suiteName = "com.chaekmeokja.screen.\(screen.rawValue)"
            UserDefaults().removePersistentDomain(forName: suiteName)
            let defaults = UserDefaults(suiteName: suiteName) ?? .standard
            let cacheDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent("screen-\(screen.rawValue)", isDirectory: true)
            try? FileManager.default.removeItem(at: cacheDirectory)

            let config = ActionSuggestFixtures.config()
            let appConfigAPI: FakeAppConfigAPI =
                switch screen {
                case .launchFailed:
                    FakeAppConfigAPI(.failure(LaunchFixtures.offline))
                case .updateRequired:
                    FakeAppConfigAPI(
                        .success(
                            AppConfig(
                                minSupportedVersion: "99.0.0", agreements: LaunchFixtures.currentAgreements,
                                bookTitleMaxLength: 100, bookAuthorMaxLength: 100)))
                default:
                    FakeAppConfigAPI(.success(config))
                }
            let agreements = screen == .agreement ? nil : LaunchFixtures.currentAgreements
            let tokens = screen == .signIn ? nil : LaunchFixtures.tokens

            let todos = ActionListFixtures.todos(from: 1, count: 3)
            let dones = ActionListFixtures.dones(from: 1, count: 2)
            let highlights = MySentencesFixtures.highlights(from: 1, count: 8)

            return AppModel(
                appVersion: "1.0.0",
                tokenStore: InMemoryTokenStore(tokens: tokens),
                appConfigAPI: appConfigAPI,
                meAPI: FakeMeAPI(.success(Me(id: LibraryFixtures.userA, agreements: agreements))),
                configStore: AppConfigStore(defaults: defaults),
                urlOpener: FakeURLOpener(),
                libraryCache: LibraryCache(directory: cacheDirectory),
                libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
                highlightsAPI: FakeHighlightListAPI(.success(MySentencesFixtures.page(highlights))),
                allBooksAPI: FakeAllBooksAPI(.success(MySentencesFixtures.books)),
                highlightDetailAPI: FakeHighlightDetailAPI(
                    detail: .success(HighlightDetailFixtures.detail(photoId: nil)),
                    similar: .success([
                        HighlightDetailFixtures.similar("hl_2", bookId: "bk_B", bookTitle: "데미안", page: 40)
                    ])
                ),
                actionsAPI: FakeActionsAPI(
                    todo: [.success(ActionListFixtures.page(todos, todo: todos.count, done: dones.count))],
                    done: [.success(ActionListFixtures.page(dones, todo: todos.count, done: dones.count))],
                    details: [.success(ActionListFixtures.todo("act_1", content: "하루 10분 쓰기"))]
                ),
                bookDetailAPI: FakeBookDetailAPI(
                    .success(
                        BookDetailFixtures.book(
                            highlightCount: highlights.count, actionCount: todos.count,
                            sessions: BookDetailFixtures.sessions(from: 1, count: 2)))
                ),
                settingsAPI: FakeSettingsAPI(.success(SettingsChangeFixtures.settings(hidePreview: false))),
                actionSuggestionAPI: FakeActionSuggestionAPI(suggestions: [.success(ActionSuggestFixtures.proposed())]),
                sessionSummaryAPI: FakeSessionSummaryAPI(
                    .success(
                        ActionSuggestFixtures.summary(actions: [
                            ActionSuggestFixtures.savedAction(1), ActionSuggestFixtures.savedAction(2),
                        ]))
                )
            )
        }
    }

    /// `-screen`으로 연 앱 화면. 시작 분기가 끝나면 `ScreenLaunch.content`를 그린다.
    struct ScreenLaunchView: View {
        let launch: ScreenLaunch
        @State private var isOpen = false
        @State private var path: [AppRoute] = []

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
                    }
                }
            }
            .environment(launch.appModel)
            .environment(launch.appModel.dataStore)
            .task {
                // 서재 위에 사용자 가이드 시트가 뜨지 않게 한다.
                GuideStore(defaults: .standard).markSeen()
                await launch.open()
                isOpen = true
            }
        }
    }
#endif
