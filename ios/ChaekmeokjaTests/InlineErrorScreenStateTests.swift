import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// SEO-230이 더한 `-screen X -state Y` 상태(실패, 404). 열었을 때 가짜가 그 실패를 내는지 `ScreenLaunch`의
/// `appModel`·`dataStore` 공개 동작과 화면 모델로 본다. 카탈로그 줄은 `ScreenCatalogTests`가 본다.
@Suite
@MainActor
struct InlineErrorScreenStateTests {
    /// 부른 결과. 서버 오류면 상태 코드.
    private enum Outcome: Equatable {
        case succeeded
        case server(Int)
        case other
    }

    private static func outcome(_ body: () async throws -> Void) async -> Outcome {
        do {
            try await body()
            return .succeeded
        } catch APIError.server(let status, _, _) {
            return .server(status)
        } catch {
            return .other
        }
    }

    private static func opened(_ screen: Screen, state: ScreenState = .standard) async -> ScreenLaunch {
        let launch = ScreenLaunch(screen, state: state)
        await launch.open()
        return launch
    }

    private static func bookModel(_ launch: ScreenLaunch) -> BookDetailModel {
        BookDetailModel(id: "bk_1", store: launch.appModel.dataStore, openRoute: { _ in })
    }

    private static func actionModel(_ launch: ScreenLaunch) -> ActionDetailModel {
        ActionDetailModel(
            id: "act_1", store: launch.appModel.dataStore, contentMaxLength: nil, openRoute: { _ in },
            onDeleted: { _ in })
    }

    // MARK: V1 독서 중 취소 실패

    @Test(
        "SEO-230 V1 -screen reading -state cancelFailed → 독서 중 화면이 뜨고 POST /sessions/{id}/cancel 가짜가 500. 대조군: -state 없음 → 500 아님"
    )
    func readingCancelFailedState() async {
        let failed = await Self.opened(.reading, state: .cancelFailed)
        let failedAPI = failed.appModel.sessionCancelAPI

        #expect(failed.appModel.presentedSession == .reading(sessionId: ScreenLaunch.sessionId))
        #expect(await Self.outcome { try await failedAPI.cancelSession(id: ScreenLaunch.sessionId) } == .server(500))

        // 대조군
        let standard = await Self.opened(.reading)
        let standardAPI = standard.appModel.sessionCancelAPI
        #expect(await Self.outcome { try await standardAPI.cancelSession(id: ScreenLaunch.sessionId) } != .server(500))
    }

    // MARK: V2 상세 지우기 실패

    @Test(
        "SEO-230 V2 -state deleteFailed로 연 책·해보기·문장 상세 → DELETE 가짜가 500, 책 상세 지우기 → deleteError \"지우지 못했어요. 다시 해 주세요\". 대조군: -state 없음 → 500 아님"
    )
    func detailDeleteFailedState() async {
        let book = await Self.opened(.book, state: .deleteFailed)
        let bookModel = Self.bookModel(book)
        await bookModel.onAppear()
        bookModel.startDelete()
        await bookModel.confirmDelete()

        #expect(bookModel.deleteError == "지우지 못했어요. 다시 해 주세요")
        #expect(await Self.outcome { try await book.appModel.dataStore.deleteBook(id: "bk_1") } == .server(500))

        let action = await Self.opened(.action, state: .deleteFailed)
        #expect(await Self.outcome { try await action.appModel.dataStore.deleteAction(id: "act_1") } == .server(500))

        let highlight = await Self.opened(.highlight, state: .deleteFailed)
        #expect(
            await Self.outcome { try await highlight.appModel.dataStore.deleteHighlight(id: "hl_1") } == .server(500))

        // 대조군
        let standardBook = await Self.opened(.book)
        #expect(
            await Self.outcome { try await standardBook.appModel.dataStore.deleteBook(id: "bk_1") } != .server(500))
        let standardAction = await Self.opened(.action)
        #expect(
            await Self.outcome { try await standardAction.appModel.dataStore.deleteAction(id: "act_1") }
                != .server(500))
        let standardHighlight = await Self.opened(.highlight)
        #expect(
            await Self.outcome { try await standardHighlight.appModel.dataStore.deleteHighlight(id: "hl_1") }
                != .server(500))
    }

    // MARK: V3 해보기 탭 지우기 실패

    @Test(
        "SEO-230 V3 -screen actions -state deleteFailed → 해보기 탭에서 act_1 지우기 → 띠 \"지우지 못했어요. 다시 해 주세요\", 실행 취소 없음. 대조군: -state 없음 → \"해보기를 지웠어요\""
    )
    func actionsDeleteFailedState() async {
        let failed = await Self.opened(.actions, state: .deleteFailed)
        let failedList = ActionListModel(store: failed.appModel.dataStore)
        await failedList.appear()
        await failedList.delete(id: "act_1")

        #expect(failedList.bannerText == "지우지 못했어요. 다시 해 주세요")
        #expect(failedList.canUndo == false)

        // 대조군
        let standard = await Self.opened(.actions)
        let standardList = ActionListModel(store: standard.appModel.dataStore)
        await standardList.appear()
        await standardList.delete(id: "act_1")

        #expect(standardList.bannerText == "해보기를 지웠어요")
    }

    // MARK: V4 계정 지우기 실패

    @Test(
        "SEO-230 V4 -screen accountDelete -state deleteFailed → 사유 고르고 지우기 → banner \"계정을 지우지 못했어요. 다시 해 주세요\", 확인 닫힘, 앱은 .main 그대로"
    )
    func accountDeleteFailedState() async {
        let launch = await Self.opened(.accountDelete, state: .deleteFailed)
        let model = launch.appModel.makeAccountDeleteModel()
        model.select(.notUsing)
        await model.requestDelete()
        await model.confirmDelete()

        #expect(model.banner == "계정을 지우지 못했어요. 다시 해 주세요")
        #expect(model.isConfirmPresented == false)
        #expect(model.isDeleting == false)
        #expect(launch.appModel.state == .main)
    }

    // MARK: V5 책 상세 문장 칸만 실패

    @Test(
        "SEO-230 V5 -screen book -state highlightsFailed → GET /books/bk_1 200, GET /highlights 실패, 책 상세 phase loaded·문장 칸 실패. 대조군: -state 없음 → 문장 줄 있음, 실패 아님"
    )
    func bookHighlightsFailedState() async {
        let failed = await Self.opened(.book, state: .highlightsFailed)
        let store = failed.appModel.dataStore

        #expect(await Self.outcome { _ = try await store.loadBook(id: "bk_1") } == .succeeded)
        #expect(
            await Self.outcome {
                _ = try await store.loadHighlights(bookId: "bk_1", query: nil, cursor: nil, limit: 3)
            } != .succeeded)
        let failedModel = Self.bookModel(failed)
        await failedModel.onAppear()
        #expect(failedModel.phase == .loaded)
        #expect(failedModel.showsHighlightsFailure == true)

        // 대조군
        let standard = await Self.opened(.book)
        let standardModel = Self.bookModel(standard)
        await standardModel.onAppear()
        #expect(standardModel.phase == .loaded)
        #expect(standardModel.showsHighlightsFailure == false)
        #expect(!standardModel.highlightRows.isEmpty)
    }

    // MARK: V6 404

    @Test(
        "SEO-230 V6 -state notFound로 연 책·해보기 상세 → GET 가짜가 404, notFoundMessage \"지운 책이에요\" / \"지운 해보기예요\". 대조군: -state 없음 → phase loaded, nil"
    )
    func detailNotFoundState() async {
        let book = await Self.opened(.book, state: .notFound)
        #expect(await Self.outcome { _ = try await book.appModel.dataStore.loadBook(id: "bk_1") } == .server(404))
        let bookModel = Self.bookModel(book)
        await bookModel.onAppear()
        #expect(bookModel.notFoundMessage == "지운 책이에요")

        let action = await Self.opened(.action, state: .notFound)
        #expect(
            await Self.outcome { _ = try await action.appModel.dataStore.loadAction(id: "act_1") } == .server(404))
        let actionModel = Self.actionModel(action)
        await actionModel.onAppear()
        #expect(actionModel.notFoundMessage == "지운 해보기예요")

        // 대조군
        let standardBook = Self.bookModel(await Self.opened(.book))
        await standardBook.onAppear()
        #expect(standardBook.phase == .loaded)
        #expect(standardBook.notFoundMessage == nil)
        let standardAction = Self.actionModel(await Self.opened(.action))
        await standardAction.onAppear()
        #expect(standardAction.phase == .loaded)
        #expect(standardAction.notFoundMessage == nil)
    }

    // MARK: V7 시작 실패

    @Test(
        "SEO-230 V7 -screen launchFailed → .launchFailed, launchFailedMessage \"인터넷에 연결되어 있지 않아요\" / -state failed(500) → \"잠시 뒤에 다시 해 주세요\""
    )
    func launchFailedStates() async {
        let offline = await Self.opened(.launchFailed)
        #expect(offline.appModel.state == .launchFailed)
        #expect(offline.appModel.launchFailedMessage == "인터넷에 연결되어 있지 않아요")

        let server = await Self.opened(.launchFailed, state: .failed)
        #expect(server.appModel.state == .launchFailed)
        #expect(server.appModel.launchFailedMessage == "잠시 뒤에 다시 해 주세요")
    }

    // MARK: V8 책 고르기 실패

    @Test(
        "SEO-230 V8 -screen bookPicker -state failed → 책 고르기 isLoadFailed, message \"책을 불러오지 못했어요\". 대조군: -state 없음 → isLoadFailed false, message nil, 읽는 책 있음"
    )
    func bookPickerFailedState() async {
        let failed = await Self.opened(.bookPicker, state: .failed)
        let failedModel = failed.bookPickerModel
        await failedModel.onAppear()

        #expect(failedModel.isLoadFailed == true)
        #expect(failedModel.message == "책을 불러오지 못했어요")

        // 대조군
        let standard = await Self.opened(.bookPicker)
        let standardModel = standard.bookPickerModel
        await standardModel.onAppear()

        #expect(standardModel.isLoadFailed == false)
        #expect(standardModel.message == nil)
        #expect(standardModel.lastReadBook != nil || !standardModel.readingBooks.isEmpty)
    }
}
