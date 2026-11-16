import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 실패·진행 안내 문구와 모델 문구 끝 마침표(화면 문구 정리 V13~V17).
@Suite
@MainActor
struct FailureCopyTests {
    private static let restoreExpired = APIError.server(
        status: 410, code: "RESTORE_EXPIRED", message: "되돌릴 수 있는 시간이 지났어요")

    private static func highlightDetail() -> HighlightDetail {
        HighlightDetailFixtures.detail(id: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132, photoId: "ph_1")
    }

    // MARK: V13 문장 지우기 실패

    @Test(
        "MY-05 V13 문장 지우기 DELETE 500 → \"지우지 못했어요. 다시 해 주세요\", 알림 뜸, 화면 그대로. 대조군: DELETE 404 → 닫힘, .deleted 1번"
    )
    func highlightDeleteFailureCopy() async throws {
        let failed = PageDeleteHarness(
            detail: Self.highlightDetail(),
            editAPI: PageDeleteFakeEditAPI(results: [.failure(PageDeleteFixtures.serverError)])
        )
        await failed.model.onAppear()
        failed.model.startDelete()
        await failed.model.confirmDelete()

        #expect(failed.editAPI.deleteCount == 1)
        #expect(failed.model.deleteError == "지우지 못했어요. 다시 해 주세요")
        #expect(failed.model.isDeleteErrorPresented == true)
        #expect(failed.model.phase == .loaded)
        #expect(failed.model.detail == Self.highlightDetail())
        #expect(failed.recorder.changes.isEmpty)
        #expect(failed.recorder.dismissCount == 0)

        // 대조군: 404 → 닫힘
        let gone = PageDeleteHarness(
            detail: Self.highlightDetail(),
            editAPI: PageDeleteFakeEditAPI(results: [.failure(PageDeleteFixtures.notFound)])
        )
        await gone.model.onAppear()
        gone.model.startDelete()
        await gone.model.confirmDelete()

        #expect(gone.recorder.changes == [.deleted(id: "hl_1")])
        #expect(gone.recorder.dismissCount == 1)
    }

    // MARK: V14 사진 저장 실패

    @Test(
        "CAP-01 V14 쓰기 실패 큐에서 확인 카드 완료 → \"사진을 저장하지 못했어요. 다시 해 주세요\", 닫기 0번 / 원본 보기에서 같은 실패 → 같은 문구. 대조군: 쓰기 성공 → message nil, 닫기 1번"
    )
    func photoSaveFailureCopy() async throws {
        // 확인 카드
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let card = ConfirmCardHarness(directory: directory, scores: [0.8])
        await card.openAndShoot()
        try card.blockQueueWrites()

        await card.model.saveAndFinish()

        #expect(card.model.message == "사진을 저장하지 못했어요. 다시 해 주세요")
        #expect(card.recorder.closeCount == 0)

        // 원본 보기
        let originalDirectory = UploadQueueDirectory()
        defer { originalDirectory.tearDown() }
        let original = ConfirmCardHarness(directory: originalDirectory, scores: [0.8])
        await original.openAndShoot()
        original.model.openOriginal()
        try #require(original.model.showsOriginal)
        try original.blockQueueWrites()

        await original.model.saveAndFinish()

        #expect(original.model.message == "사진을 저장하지 못했어요. 다시 해 주세요")
        #expect(original.recorder.closeCount == 0)

        // 대조군: 쓰기 성공
        let okDirectory = UploadQueueDirectory()
        defer { okDirectory.tearDown() }
        let success = ConfirmCardHarness(directory: okDirectory, scores: [0.8])
        await success.openAndShoot()

        await success.model.saveAndFinish()

        #expect(success.model.message == nil)
        #expect(success.recorder.closeCount == 1)
    }

    // MARK: V15 그대로 두는 실패 문구

    @Test(
        "MY-09 V15 그대로 두는 실패 문구: restore 410 → 띠 \"되살리지 못했어요\" / 더 불러오기 연결 실패 → \"더 불러오지 못했어요\" / 다시 제안 503 → \"다시 제안하지 못했어요. 잠시 뒤에 다시 해 주세요\", 연결 실패 → \"다시 제안하지 못했어요. 다시 해 주세요\""
    )
    func keptFailureCopy() async throws {
        // restore 410
        let todos = ActionListFixtures.todos(from: 1, count: 3)
        let actionsAPI = FakeActionsAPI(
            todo: [.success(ActionListFixtures.page(todos, todo: 3, done: 0))],
            restores: [.failure(Self.restoreExpired)]
        )
        let actions = ActionDeleteUndoHarness(actionsAPI: actionsAPI)
        await actions.model.appear()
        await actions.model.delete(id: "act_2")
        await actions.model.undo()

        #expect(actionsAPI.restoreCalls == ["act_2"])
        #expect(actions.model.bannerText == "되살리지 못했어요")

        // 더 불러오기 연결 실패
        let sentences = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(
                    MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 20), nextCursor: "c1")),
                .failure(MySentencesFixtures.offline)
            )
        )
        await sentences.model.onAppear()
        let lastID = try #require(sentences.model.rows.last?.id)
        await sentences.model.rowDidAppear(id: lastID)

        #expect(sentences.highlightsAPI.callCount == 2)
        #expect(sentences.model.loadMoreMessage == "더 불러오지 못했어요")

        // 다시 제안 503
        let unavailable = await ActionFinishSetup.loaded()
        unavailable.suggestionAPI.scriptRegenerate(.failure(ActionSuggestFixtures.unavailable))
        await unavailable.model.regenerate()
        await ActionSuggestWaiting.until { unavailable.model.banner != nil && !unavailable.model.isBusy }

        #expect(unavailable.model.banner == "다시 제안하지 못했어요. 잠시 뒤에 다시 해 주세요")

        // 다시 제안 연결 실패
        let offline = await ActionFinishSetup.loaded()
        offline.suggestionAPI.scriptRegenerate(.failure(ActionSuggestFixtures.offline))
        await offline.model.regenerate()
        await ActionSuggestWaiting.until { offline.model.banner != nil && !offline.model.isBusy }

        #expect(offline.model.banner == "다시 제안하지 못했어요. 다시 해 주세요")
    }

    // MARK: V16 되짚어 보기 올리기 안내

    @Test(
        "REV-08 V16 ReviewView에 Text(\"사진을 올리고 있어요\") 1번, Text(\"올리는 중\") 0번. 대조군: 이 세션 큐에 1장 → \"1장 올리는 중\", Text(\"소화 중\") 1번, Text(\"소화 중이에요\") 1번"
    )
    func reviewUploadingCopy() async throws {
        let source = try Self.reviewViewSource()
        #expect(Self.count(of: "Text(\"사진을 올리고 있어요\")", in: source) == 1)
        #expect(Self.count(of: "Text(\"올리는 중\")", in: source) == 0)
        // 대조군: 소화 안내는 그대로.
        // "소화 중" 띠는 DS ProgressBanner가 그린다.
        #expect(Self.count(of: "ProgressBanner(", in: source) == 1)
        #expect(Self.count(of: "Text(\"소화 중이에요\")", in: source) == 1)

        // 대조군: 업로드 띠
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let meta = try await ReviewQueueSeed.photo(
            upload, sessionId: ReviewFixtures.sessionId, shotOrder: 2, photoId: "ph_q2")
        try #require(await upload.item(meta.key)?.state == .put)
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo("ph_q2", shotOrder: 2, status: .registered),
                    ],
                    pollAfterMs: nil
                )),
            upload: upload
        )

        await harness.model.onAppear()

        #expect(harness.model.uploadBannerText == "1장 올리는 중")
    }

    // MARK: V17 모델 문구 끝 마침표

    @Test("SET-04 V17 큐 2장 로그아웃 막힘 문구 끝 마침표 없음")
    func logoutBlockedMessageHasNoPeriod() async throws {
        let photoRoot = UploadQueueDirectory()
        let seeder = PhotoSeeder(root: photoRoot.url, userId: LibraryFixtures.userA, start: Date())
        let first = try await seeder.captured(at: Date())
        let second = try await seeder.captured(at: Date())
        let photoAPI = FakePhotoUploadAPI()
        photoAPI.failRegister(key: first.key, with: UploadQueueFixtures.offline)
        photoAPI.failRegister(key: second.key, with: UploadQueueFixtures.offline)
        let harness = SettingsLogoutHarness(photoRoot: photoRoot, photoAPI: photoAPI)
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let queue = try #require(harness.model.uploadQueue)
        try #require(await queue.pendingCount() == 2)
        let settings = harness.model.makeSettingsModel()

        settings.requestLogout()
        await settings.confirmLogout()
        await harness.settle()

        #expect(settings.logoutBlockedMessage == "사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요")
    }

    @Test(
        "SET-04 V17 계정 지우기 확인 본문 끝 마침표 없음: 올리지 않은 사진 3장 → \"… 올리지 않은 사진 3장도 지워져요\", 0장 → \"… 되돌릴 수 없어요\""
    )
    func accountDeleteConfirmHasNoPeriod() async throws {
        let three = AccountDeleteModel(
            accountDeleteAPI: FakeAccountDeleteAPI(),
            pendingPhotoCount: { 3 },
            otherTextMaxLength: nil,
            onDeleted: {}
        )
        await three.requestDelete()
        #expect(three.isConfirmPresented)
        #expect(
            three.confirmMessage
                == "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요. 올리지 않은 사진 3장도 지워져요"
                || three.confirmMessage == "되돌릴 수 없어요. 올리지 않은 사진 3장도 지워져요")

        let zero = AccountDeleteModel(
            accountDeleteAPI: FakeAccountDeleteAPI(),
            pendingPhotoCount: { 0 },
            otherTextMaxLength: nil,
            onDeleted: {}
        )
        await zero.requestDelete()
        #expect(zero.isConfirmPresented)
        #expect(
            zero.confirmMessage == "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요" || zero.confirmMessage == "되돌릴 수 없어요")
    }

    @Test("SET-04 V17 책 지우기 확인 본문 끝 마침표 없음")
    func bookDeleteConfirmHasNoPeriod() async throws {
        let harness = BookEditHarness(bookEditAPI: FakeBookEditAPI(deletes: [nil]))
        await harness.model.onAppear()
        harness.model.startDelete()

        #expect(harness.model.isDeleteConfirmPresented)
        #expect(harness.model.deleteConfirmMessage == "이 책에서 남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요")
    }

    @Test("SET-04 V17 문장 지우기 확인 본문 끝 마침표 없음")
    func highlightDeleteConfirmHasNoPeriod() {
        #expect(HighlightDetailModel.deleteConfirmMessage == "목록과 검색에서 빠져요. 이 문장에서 나온 해보기는 남고, 출처는 지운 문장으로 보여요")
    }

    @Test("SET-04 V17 해보기 제안 503 → 안내 본문 끝 마침표 없음")
    func suggestUnavailableDetailHasNoPeriod() async throws {
        let harness = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.unavailable))
        try #require(harness.model.phase == .unavailable)

        #expect(harness.model.statusDetail == "남긴 문장은 모두 저장됐어요. 잠시 뒤에 다시 해 보거나 넘어가도 돼요")
    }

    // MARK: - 소스 읽기

    private static func reviewViewSource() throws -> String {
        let directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .appendingPathComponent("Chaekmeokja", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let matches = enumerator.compactMap { $0 as? URL }.filter { $0.lastPathComponent == "ReviewView.swift" }
        try #require(matches.count == 1, "ReviewView.swift를 하나만 찾아야 한다: \(matches)")
        let source = try String(contentsOf: matches[0], encoding: .utf8)
        return source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
