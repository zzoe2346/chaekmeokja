import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 실패를 알림창 대신 화면 안 오류로 보이기(SEO-230)의 문구와 상태. 화면 모델과 기존 하네스로 본다.
/// 배치(알림창, 화면 안 오류 자리)는 `InlineErrorSourceTests`, `-state` 가짜는 `InlineErrorScreenStateTests`.
@Suite
@MainActor
struct InlineErrorModelTests {
    private typealias Fixtures = InlineErrorFixtures

    private static let offlineText = "인터넷에 연결되어 있지 않아요"
    private static let deleteFailedText = "지우지 못했어요. 다시 해 주세요"
    private static let changeFailedText = "바꾸지 못했어요. 다시 해 주세요"

    // MARK: 도우미(MainActor 화면 모델을 기다린다)

    /// 책 상세에서 지우기를 확인했을 때의 `deleteError`.
    private static func bookDeleteError(_ error: APIError) async -> String? {
        let harness = BookEditHarness(bookEditAPI: FakeBookEditAPI(deletes: [error]))
        await harness.model.onAppear()
        harness.model.startDelete()
        await harness.model.confirmDelete()
        #expect(harness.bookEditAPI.deleteCalls == ["bk_1"])
        #expect(harness.model.phase == .loaded)
        #expect(harness.recorder.deletedCount == 0)
        return harness.model.deleteError
    }

    /// 책 상세에서 상태 바꾸기를 눌렀을 때의 `statusError`.
    private static func bookStatusError(_ error: APIError) async -> String? {
        let harness = BookEditHarness(bookEditAPI: FakeBookEditAPI(updates: [.failure(error)]))
        await harness.model.onAppear()
        await harness.model.toggleBookStatus()
        #expect(harness.bookEditAPI.updateCalls.count == 1)
        return harness.model.statusError
    }

    /// 해보기 상세에서 지웠을 때의 `deleteError`.
    private static func actionDeleteError(_ error: APIError) async -> String? {
        let api = FakeActionsAPI(
            todo: [], deletes: [.failure(error)], details: [.success(ActionListFixtures.todo("act_1"))])
        let harness = ActionDetailHarness(actionsAPI: api)
        await harness.model.onAppear()
        await harness.model.delete()
        #expect(api.deleteCalls == ["act_1"])
        #expect(harness.model.phase == .loaded)
        #expect(harness.recorder.deletedIDs.isEmpty)
        return harness.model.deleteError
    }

    /// 해보기 상세에서 "해봤어요"를 눌렀을 때의 `statusError`.
    private static func actionStatusError(_ error: APIError) async -> String? {
        let api = FakeActionsAPI(
            todo: [], updates: [.failure(error)], details: [.success(ActionListFixtures.todo("act_1"))])
        let harness = ActionDetailHarness(actionsAPI: api)
        await harness.model.onAppear()
        await harness.model.toggleStatus()
        #expect(api.updateCalls.count == 1)
        return harness.model.statusError
    }

    /// 문장 상세에서 지우기를 확인했을 때의 `deleteError`와 `isDeleteErrorPresented`.
    private static func highlightDelete(_ error: APIError) async -> (message: String?, isPresented: Bool) {
        let harness = PageDeleteHarness(editAPI: PageDeleteFakeEditAPI(results: [.failure(error)]))
        await harness.model.onAppear()
        harness.model.startDelete()
        await harness.model.confirmDelete()
        #expect(harness.editAPI.deleteIDs == ["hl_1"])
        #expect(harness.model.phase == .loaded)
        #expect(harness.recorder.dismissCount == 0)
        return (harness.model.deleteError, harness.model.isDeleteErrorPresented)
    }

    /// 해볼 것 act_1~3이 있는 해보기 탭에서 act_2를 밀어 지웠을 때.
    private static func listDelete(_ result: Result<Void, APIError>) async -> ActionDeleteUndoHarness {
        let todos = ActionListFixtures.todos(from: 1, count: 3)
        let api = FakeActionsAPI(
            todo: [.success(ActionListFixtures.page(todos, todo: 3, done: 0))], deletes: [result])
        let harness = ActionDeleteUndoHarness(actionsAPI: api)
        await harness.model.appear()
        await harness.model.delete(id: "act_2")
        #expect(api.deleteCalls == ["act_2"])
        return harness
    }

    /// 해보기 탭에서 act_2를 체크했을 때의 띠.
    private static func listToggleBanner(_ error: APIError) async -> String? {
        let todos = ActionListFixtures.todos(from: 1, count: 3)
        let harness = ActionListHarness(
            actionsAPI: FakeActionsAPI(
                todo: [.success(ActionListFixtures.page(todos, todo: 3, done: 0))], updates: [.failure(error)]))
        await harness.model.appear()
        await harness.model.toggle(id: "act_2")
        #expect(harness.actionsAPI.updateCalls.count == 1)
        #expect(harness.model.todoRows.first { $0.id == "act_2" }?.isDone == false)
        return harness.model.bannerText
    }

    /// 설정에서 미리 보기 숨기기를 켰을 때의 띠.
    private static func settingsBanner(_ error: APIError) async -> String? {
        let harness = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
            settingsAPI: FakeSettingsAPI(.failure(error)))
        await harness.model.setHidePreview(true)
        #expect(harness.settingsAPI.callCount == 1)
        #expect(harness.model.hidePreview == false)
        return harness.model.banner
    }

    /// 계정 지우기 사유를 고르고 확인했을 때의 모델.
    private static func accountDelete(_ error: APIError) async -> AccountDeleteModel {
        let api = FakeAccountDeleteAPI(results: [.failure(error)])
        let model = AccountDeleteModel(accountDeleteAPI: api)
        model.select(.notUsing)
        await model.requestDelete()
        await model.confirmDelete()
        #expect(api.reasons.count == 1)
        return model
    }

    /// 앱을 열었을 때의 상태와 시작 실패 본문.
    private static func launch(
        appConfig: Result<AppConfig, APIError> = .success(LaunchFixtures.config()),
        me: Result<Me, APIError> = .success(LaunchFixtures.me())
    ) async -> (state: AppState, message: String) {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchHarness(
            appConfigAPI: FakeAppConfigAPI(appConfig), meAPI: FakeMeAPI(me), defaults: storage.defaults)
        await harness.model.start()
        return (harness.model.state, harness.model.launchFailedMessage)
    }

    // MARK: V1 독서 취소

    @Test(
        "SEO-230 V1 독서 취소 500 → cancelErrorMessage 있음, 닫히지 않음, dismissCancelError()로 지워짐 / 연결 실패 → \"인터넷에 연결되어 있지 않아요\""
    )
    func readingCancelFailureStaysOnScreen() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let failed = ReadingCancelHarness(
            serverPhotoCount: 0, cancelAPI: FakeSessionCancelAPI(.failure(Fixtures.serverError)), directory: directory)
        await failed.model.onAppear()

        await failed.model.cancelTapped()

        #expect(failed.cancelAPI.calls == ["se_1"])
        #expect(failed.cancels.cancelledCount == 0)
        #expect(failed.model.session != nil)
        #expect(failed.model.isCancelling == false)
        #expect(failed.model.cancelErrorMessage != nil)
        failed.model.dismissCancelError()
        #expect(failed.model.cancelErrorMessage == nil)

        // 연결 실패
        let offlineDirectory = UploadQueueDirectory()
        defer { offlineDirectory.tearDown() }
        let offline = ReadingCancelHarness(
            serverPhotoCount: 0, cancelAPI: FakeSessionCancelAPI(.failure(Fixtures.offline)),
            directory: offlineDirectory)
        await offline.model.onAppear()

        await offline.model.cancelTapped()

        #expect(offline.cancels.cancelledCount == 0)
        #expect(offline.model.cancelErrorMessage == "인터넷에 연결되어 있지 않아요")
    }

    // MARK: V2 상세 지우기 실패

    @Test(
        "SEO-230 V2 문장·책·해보기 상세 DELETE 500 → 세 곳 모두 deleteError \"지우지 못했어요. 다시 해 주세요\", 화면 그대로, 닫힘 0번. 문장 상세 isDeleteErrorPresented true"
    )
    func detailDeleteFailureMessage() async throws {
        let highlight = await Self.highlightDelete(Fixtures.serverError)
        #expect(highlight.message == "지우지 못했어요. 다시 해 주세요")
        #expect(highlight.isPresented == true)

        #expect(await Self.bookDeleteError(Fixtures.serverError) == "지우지 못했어요. 다시 해 주세요")
        #expect(await Self.actionDeleteError(Fixtures.serverError) == "지우지 못했어요. 다시 해 주세요")
    }

    // MARK: V3 해보기 탭 밀어서 지우기 실패

    @Test(
        "SEO-230 V3 해보기 탭 밀어서 지우기 500 → 띠 \"지우지 못했어요. 다시 해 주세요\", 실행 취소 없음, 줄 되돌아옴. 대조군: 204 → 띠 \"해보기를 지웠어요\", 실행 취소 있음"
    )
    func listDeleteFailureToastHasNoUndo() async throws {
        let failed = await Self.listDelete(.failure(Fixtures.serverError))

        #expect(failed.model.bannerText == "지우지 못했어요. 다시 해 주세요")
        #expect(failed.model.canUndo == false)
        #expect(failed.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])

        // 대조군: 204
        let deleted = await Self.listDelete(.success(()))

        #expect(deleted.model.bannerText == "해보기를 지웠어요")
        #expect(deleted.model.canUndo == true)
        #expect(deleted.model.todoRows.map(\.id) == ["act_1", "act_3"])
    }

    // MARK: V4 계정 지우기 실패

    @Test(
        "SEO-230 V4 계정 지우기 500 / 연결 실패 → banner \"계정을 지우지 못했어요. 다시 해 주세요\", 확인 닫힘, 지우는 중 아님. 대조군: 422 → \"입력한 내용을 확인해 주세요\""
    )
    func accountDeleteFailureBanner() async throws {
        for error in [Fixtures.serverError, Fixtures.offline] {
            let model = await Self.accountDelete(error)
            #expect(model.banner == "계정을 지우지 못했어요. 다시 해 주세요")
            #expect(model.isConfirmPresented == false)
            #expect(model.isDeleting == false)
        }

        // 대조군: 422
        let invalid = await Self.accountDelete(Fixtures.validation)
        #expect(invalid.banner == "입력한 내용을 확인해 주세요")
    }

    // MARK: V5 책 상세 문장 칸만 실패

    @Test(
        "SEO-230 V5 책 상세에서 책은 200, 문장 목록만 연결 실패 → phase loaded, 문장 칸 실패(showsHighlightsFailure), 빈 안내 없음. 문장 칸 다시 해 보기 200 → 줄 2개. 대조군: 책도 실패 → phase failed, 문장 칸 실패 아님"
    )
    func bookHighlightsOnlyFailure() async throws {
        let highlights = BookDetailFixtures.highlights(from: 1, count: 2)
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book(highlightCount: 2))),
            highlightsAPI: FakeBookHighlightsAPI(
                .failure(Fixtures.offline), .success(BookDetailFixtures.highlightPage(highlights)))
        )
        await harness.model.onAppear()

        #expect(harness.model.phase == .loaded)
        #expect(harness.model.title == "아주 작은 습관의 힘")
        #expect(harness.model.showsHighlightsFailure == true)
        #expect(harness.model.highlightRows.isEmpty)
        #expect(harness.model.emptyHintText == nil)

        await harness.model.retryHighlights()

        #expect(harness.model.showsHighlightsFailure == false)
        #expect(harness.model.highlightRows.map(\.id) == ["hl_1", "hl_2"])

        // 대조군: 책도 실패
        let whole = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.failure(Fixtures.offline)),
            highlightsAPI: FakeBookHighlightsAPI(.failure(Fixtures.offline))
        )
        await whole.model.onAppear()

        #expect(whole.model.phase == .failed)
        #expect(whole.model.showsHighlightsFailure == false)
    }

    // MARK: V6 404 문구

    @Test(
        "SEO-230 V6 책 상세 404 → \"지운 책이에요\", 해보기 상세 404 → \"지운 해보기예요\". 대조군: 책 연결 실패 → notFoundMessage nil, \"책을 불러오지 못했어요\" / 해보기 200 → nil"
    )
    func detailNotFoundMessages() async throws {
        let missingBook = BookDetailHarness(id: "bk_9", bookDetailAPI: FakeBookDetailAPI(.failure(Fixtures.notFound)))
        await missingBook.model.onAppear()

        #expect(missingBook.model.phase == .notFound)
        #expect(missingBook.model.notFoundMessage == "지운 책이에요")

        let missingAPI = FakeActionsAPI(todo: [], details: [.failure(Fixtures.notFound)])
        let missingAction = ActionDetailHarness(id: "act_9", actionsAPI: missingAPI)
        await missingAction.model.onAppear()

        #expect(missingAction.model.phase == .notFound)
        #expect(missingAction.model.notFoundMessage == "지운 해보기예요")

        // 대조군
        let offlineBook = BookDetailHarness(bookDetailAPI: FakeBookDetailAPI(.failure(Fixtures.offline)))
        await offlineBook.model.onAppear()

        #expect(offlineBook.model.phase == .failed)
        #expect(offlineBook.model.notFoundMessage == nil)
        #expect(offlineBook.model.failureMessage == "책을 불러오지 못했어요")

        let foundAPI = FakeActionsAPI(todo: [], details: [.success(ActionListFixtures.todo("act_1"))])
        let found = ActionDetailHarness(actionsAPI: foundAPI)
        await found.model.onAppear()

        #expect(found.model.phase == .loaded)
        #expect(found.model.notFoundMessage == nil)
    }

    @Test(
        "SEO-230 V6 책 고르기에서 고른 책 시작 404 → message \"지운 책이에요\", 목록 다시 받음. 대조군: 500 → \"잠시 뒤에 다시 해 주세요\""
    )
    func bookPickerStartNotFound() async throws {
        let missing = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [Fixtures.readingPage, Fixtures.readingPage]),
            sessionStartAPI: FakeSessionStartAPI(.failure(Fixtures.notFound)), finishedBookCount: 0)
        await missing.model.onAppear()
        let callsBefore = missing.booksAPI.calls.count

        await missing.model.start(bookId: "bk_2")

        #expect(missing.sessionStartAPI.bookIds == ["bk_2"])
        #expect(missing.model.message == "지운 책이에요")
        #expect(missing.booksAPI.calls.count == callsBefore + 1)
        #expect(missing.startedSessionIds.ids.isEmpty)

        // 대조군: 500
        let failing = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [Fixtures.readingPage]),
            sessionStartAPI: FakeSessionStartAPI(.failure(Fixtures.serverError)), finishedBookCount: 0)
        await failing.model.onAppear()

        await failing.model.start(bookId: "bk_2")

        #expect(failing.sessionStartAPI.bookIds == ["bk_2"])
        #expect(failing.model.message == "잠시 뒤에 다시 해 주세요")
    }

    // MARK: V7 시작 실패 본문

    @Test(
        "SEO-230 V7 시작 실패: /app-config 연결 실패·시간 초과(.timedOut), GET /me 연결 실패(둔 동의 없음) → .launchFailed, \"인터넷에 연결되어 있지 않아요\". 대조군: /app-config 500, GET /me 500 → \"잠시 뒤에 다시 해 주세요\""
    )
    func launchFailedMessageByCause() async throws {
        let configOffline = await Self.launch(appConfig: .failure(Fixtures.offline))
        #expect(configOffline.state == .launchFailed)
        #expect(configOffline.message == "인터넷에 연결되어 있지 않아요")

        let configTimedOut = await Self.launch(appConfig: .failure(Fixtures.timedOut))
        #expect(configTimedOut.state == .launchFailed)
        #expect(configTimedOut.message == "인터넷에 연결되어 있지 않아요")

        let meOffline = await Self.launch(me: .failure(Fixtures.offline))
        #expect(meOffline.state == .launchFailed)
        #expect(meOffline.message == "인터넷에 연결되어 있지 않아요")

        // 대조군: 연결 문제가 아님
        let configServer = await Self.launch(appConfig: .failure(Fixtures.serverError))
        #expect(configServer.state == .launchFailed)
        #expect(configServer.message == "잠시 뒤에 다시 해 주세요")

        let meServer = await Self.launch(me: .failure(Fixtures.serverError))
        #expect(meServer.state == .launchFailed)
        #expect(meServer.message == "잠시 뒤에 다시 해 주세요")
    }

    // MARK: V8 책 고르기 불러오기 실패

    @Test(
        "SEO-230 V8 책 고르기 읽는 책 첫 쪽 연결 실패, 보일 책 없음 → isLoadFailed, message \"책을 불러오지 못했어요\". retry() 200 → message nil, isLoadFailed false, 책 보임"
    )
    func bookPickerLoadFailureRetries() async throws {
        let api = InlineErrorBooksAPI(reading: [.failure(Fixtures.offline), .success(Fixtures.readingPage)])
        let model = BookPickerModel(
            store: DataStore(booksAPI: api), sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_new")),
            finishedBookCount: 0)
        await model.onAppear()

        #expect(api.readingCalls == 1)
        #expect(model.isLoadFailed == true)
        #expect(model.message == "책을 불러오지 못했어요")
        #expect(model.lastReadBook == nil)
        #expect(model.readingBooks.isEmpty)

        await model.retry()

        #expect(api.readingCalls == 2)
        #expect(model.isLoadFailed == false)
        #expect(model.message == nil)
        #expect(model.lastReadBook?.id == "bk_1")
        #expect(model.readingBooks.map(\.id) == ["bk_2"])
    }

    @Test(
        "SEO-230 V8 대조군: 첫 쪽 200 → isLoadFailed false, message nil / 책을 보인 뒤 새로 고침 연결 실패 → 책 그대로, isLoadFailed false"
    )
    func bookPickerLoadFailureNeedsNoBooks() async throws {
        let api = InlineErrorBooksAPI(reading: [.success(Fixtures.readingPage), .failure(Fixtures.offline)])
        let model = BookPickerModel(
            store: DataStore(booksAPI: api), sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_new")),
            finishedBookCount: 0)
        await model.onAppear()

        #expect(model.isLoadFailed == false)
        #expect(model.message == nil)
        #expect(model.lastReadBook?.id == "bk_1")

        await model.refresh()

        #expect(api.readingCalls == 2)
        #expect(model.isLoadFailed == false)
        #expect(model.lastReadBook?.id == "bk_1")
        #expect(model.readingBooks.map(\.id) == ["bk_2"])
    }

    // MARK: V9 ErrorText를 거치는 상태 바꾸기·지우기 실패

    @Test(
        "SEO-230 V9 ErrorText.failed(.change/.delete/.complete) → \"바꾸지·지우지·마치지 못했어요. 다시 해 주세요\", 연결 실패·시간 초과 → 연결 문구, 500 → 동작 문구. 대조군: .save는 \"저장하지 못했어요. 다시 해 주세요\""
    )
    func errorTextHasChangeDeleteComplete() {
        #expect(ErrorText.failed(.change) == "바꾸지 못했어요. 다시 해 주세요")
        #expect(ErrorText.failed(.delete) == "지우지 못했어요. 다시 해 주세요")
        #expect(ErrorText.failed(.complete) == "마치지 못했어요. 다시 해 주세요")

        #expect(ErrorText.message(for: Fixtures.offline, failed: .delete) == "인터넷에 연결되어 있지 않아요")
        #expect(ErrorText.message(for: Fixtures.timedOut, failed: .change) == "인터넷에 연결되어 있지 않아요")
        #expect(ErrorText.message(for: Fixtures.offline, failed: .complete) == "인터넷에 연결되어 있지 않아요")
        #expect(ErrorText.message(for: Fixtures.serverError, failed: .delete) == "지우지 못했어요. 다시 해 주세요")
        #expect(ErrorText.message(for: Fixtures.serverError, failed: .change) == "바꾸지 못했어요. 다시 해 주세요")
        #expect(ErrorText.message(for: Fixtures.serverError, failed: .complete) == "마치지 못했어요. 다시 해 주세요")

        // 대조군
        #expect(ErrorText.failed(.save) == "저장하지 못했어요. 다시 해 주세요")
        #expect(ErrorText.message(for: Fixtures.serverError) == "잠시 뒤에 다시 해 주세요")
    }

    @Test(
        "SEO-230 V9 책·해보기·문장 상세 지우기와 책·해보기 상태 바꾸기 연결 실패 → \"인터넷에 연결되어 있지 않아요\". 대조군: 500 → \"지우지 못했어요. 다시 해 주세요\" / \"바꾸지 못했어요. 다시 해 주세요\""
    )
    func detailFailuresGoThroughErrorText() async throws {
        #expect(await Self.bookDeleteError(Fixtures.offline) == Self.offlineText)
        #expect(await Self.actionDeleteError(Fixtures.offline) == Self.offlineText)
        #expect(await Self.highlightDelete(Fixtures.offline).message == Self.offlineText)
        #expect(await Self.bookStatusError(Fixtures.offline) == Self.offlineText)
        #expect(await Self.actionStatusError(Fixtures.offline) == Self.offlineText)

        // 대조군: 500
        #expect(await Self.bookDeleteError(Fixtures.serverError) == Self.deleteFailedText)
        #expect(await Self.actionDeleteError(Fixtures.serverError) == Self.deleteFailedText)
        #expect(await Self.highlightDelete(Fixtures.serverError).message == Self.deleteFailedText)
        #expect(await Self.bookStatusError(Fixtures.serverError) == Self.changeFailedText)
        #expect(await Self.actionStatusError(Fixtures.serverError) == Self.changeFailedText)
    }

    @Test(
        "SEO-230 V9 해보기 탭 밀어서 지우기·체크와 설정 토글 연결 실패 → 띠 \"인터넷에 연결되어 있지 않아요\", 실행 취소 없음. 대조군: 500 → \"지우지 못했어요. 다시 해 주세요\" / \"바꾸지 못했어요. 다시 해 주세요\""
    )
    func listAndSettingsFailuresGoThroughErrorText() async throws {
        let offlineDelete = await Self.listDelete(.failure(Fixtures.offline))
        #expect(offlineDelete.model.bannerText == Self.offlineText)
        #expect(offlineDelete.model.canUndo == false)
        #expect(offlineDelete.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(await Self.listToggleBanner(Fixtures.offline) == Self.offlineText)
        #expect(await Self.settingsBanner(Fixtures.offline) == Self.offlineText)

        // 대조군: 500
        let serverDelete = await Self.listDelete(.failure(Fixtures.serverError))
        #expect(serverDelete.model.bannerText == Self.deleteFailedText)
        #expect(await Self.listToggleBanner(Fixtures.serverError) == Self.changeFailedText)
        #expect(await Self.settingsBanner(Fixtures.serverError) == Self.changeFailedText)
    }
}
