import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// Debug 실행 인자 `-screen <case>`로 화면을 바로 여는 것(SEO-134).
@MainActor
@Suite
struct ScreenLaunchTests {
    @Test("SEO-134 V1 -screen library로 열면 로그인 없이 책이 든 서재가 나온다")
    func libraryWithoutSignIn() async throws {
        let screen = try #require(Screen(arguments: ["Chaekmeokja", "-screen", "library"]))
        #expect(screen == .library)

        let launch = ScreenLaunch(screen)
        await launch.open()

        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.selectedTab == .library)
        let library = try await launch.appModel.libraryAPI.library()
        #expect(!library.readingBooks.isEmpty)
        #expect(library.readingBookTotal > 0)
    }

    @Test("SEO-134 V2 Screen의 case마다 -screen <case>로 그 화면이 열린다", arguments: Screen.allCases)
    func everyScreenOpens(screen: Screen) async throws {
        #expect(Screen(arguments: ["Chaekmeokja", "-screen", screen.rawValue]) == screen)

        let launch = ScreenLaunch(screen)
        await launch.open()
        let model = launch.appModel

        switch screen {
        case .gallery:
            #expect(launch.content == .gallery)
        case .signIn:
            #expect(model.state == .signIn)
        case .agreement:
            #expect(model.state == .agreement)
        case .updateRequired:
            #expect(model.state == .updateRequired)
        case .launchFailed:
            #expect(model.state == .launchFailed)
        case .library:
            #expect(model.state == .main)
            #expect(model.selectedTab == .library)
        case .highlights:
            #expect(model.state == .main)
            #expect(model.selectedTab == .highlights)
            let page = try await model.highlightsAPI.list(bookId: nil, query: nil, cursor: nil)
            #expect(!page.items.isEmpty)
        case .actions:
            #expect(model.state == .main)
            #expect(model.selectedTab == .actions)
            let page = try await model.actionsAPI.list(status: .todo, bookId: nil, cursor: nil, limit: 20)
            #expect(!page.items.isEmpty)
        case .book:
            let route = try #require(launch.content.route)
            #expect(route.screen == .book)
            let book = try await model.bookDetailAPI.bookDetail(id: route.id)
            #expect(!book.title.isEmpty)
        case .highlight:
            let route = try #require(launch.content.route)
            #expect(route.screen == .highlight)
            let detail = try await model.highlightDetailAPI.detail(id: route.id)
            #expect(!detail.text.isEmpty)
        case .action:
            let route = try #require(launch.content.route)
            #expect(route.screen == .action)
            let action = try await model.actionsAPI.actionDetail(id: route.id)
            #expect(!action.content.isEmpty)
        case .settings:
            #expect(launch.content.route == .settings)
            #expect(model.state == .main)
        case .accountDelete:
            #expect(launch.content.route == .accountDelete)
            #expect(model.state == .main)
        case .reviewCard:
            #expect(model.state == .main)
            #expect(model.reviewCard != nil)
        case .actionSuggest:
            #expect(model.state == .main)
            #expect(model.presentedSession == .action(sessionId: ScreenLaunch.sessionId))
        case .summary:
            #expect(model.state == .main)
            #expect(model.presentedSession == .summary(sessionId: ScreenLaunch.sessionId))
        case .reading:
            #expect(model.state == .main)
            #expect(model.presentedSession == .reading(sessionId: ScreenLaunch.sessionId))
        case .capture:
            #expect(launch.content == .alone(.capture))
        case .review:
            #expect(model.state == .main)
            #expect(model.presentedSession == .review(sessionId: ScreenLaunch.sessionId))
        case .feelingStep:
            #expect(model.state == .main)
            let feeling: (sessionId: String, highlightIds: [String])? =
                if case .feeling(let sessionId, let highlightIds, _) = model.presentedSession {
                    (sessionId, highlightIds)
                } else {
                    nil
                }
            #expect(feeling?.sessionId == ScreenLaunch.sessionId)
            let firstId = try #require(feeling?.highlightIds.first)
            let detail = try await model.highlightDetailAPI.detail(id: firstId)
            #expect(!detail.text.isEmpty)
        case .bookAdd:
            #expect(launch.content == .sheet(.bookAdd))
        case .bookPicker:
            #expect(launch.content == .sheet(.bookPicker))
        case .guide:
            #expect(launch.content == .sheet(.guide))
        case .bookFilter:
            #expect(launch.content == .sheet(.bookFilter))
        case .openSourceLicenses:
            #expect(launch.content == .alone(.openSourceLicenses))
        case .launching:
            #expect(model.state == .launching)
        }
    }

    @Test("SEO-134 V2 -screen이 없거나 모르는 이름이면 화면을 바로 열지 않는다")
    func noScreenArgument() {
        #expect(Screen(arguments: ["Chaekmeokja"]) == nil)
        #expect(Screen(arguments: ["Chaekmeokja", "-screen"]) == nil)
        #expect(Screen(arguments: ["Chaekmeokja", "-screen", "nothing"]) == nil)
    }
}
