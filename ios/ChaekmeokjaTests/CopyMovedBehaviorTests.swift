import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문구가 카탈로그에 있는 화면들의 동작 판정. 문구 글자 자체는 `CopyCatalogMoveTests` V7이 본다.
@Suite
@MainActor
struct CopyMovedBehaviorTests {
    @Test(
        "V11 (LIB-04 V11) 기록 5개(3개 보임) → \"기록 2개 더 보기\" / 누르면 5개 / 접기 → ses_1~ses_3, \"기록 2개 더 보기\" 다시 보임"
    )
    func sessionsExpandAndCollapse() async throws {
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(BookDetailFixtures.book(sessions: BookDetailFixtures.sessions(from: 1, count: 5)))))
        await harness.model.onAppear()

        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3"])
        #expect(harness.model.moreSessionsText == "기록 2개 더 보기")

        harness.model.showAllSessions()

        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3", "ses_4", "ses_5"])
        #expect(harness.model.moreSessionsText == nil)

        harness.model.hideAllSessions()

        #expect(harness.model.showsAllSessions == false)
        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3"])
        #expect(harness.model.moreSessionsText == "기록 2개 더 보기")
    }

    @Test(
        "V14 (SET-05 V26) 계정 지우기 요청 → 확인 알림 뜸, 본문 \"되돌릴 수 없어요\""
    )
    func deleteReasonUsesToolbarCancelAndBottomBar() async throws {
        let model = AccountDeleteModel(accountDeleteAPI: FakeAccountDeleteAPI())
        await model.requestDelete()
        #expect(model.isConfirmPresented)
        #expect(model.confirmMessage == "되돌릴 수 없어요")
    }

    @Test(
        "V15 (REV-08 V16) 이 세션 큐에 1장 → 띠 마지막 칸 \"2번째 사진, 올리는 중\""
    )
    func reviewUploadingCopy() async throws {
        // 업로드 띠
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

        #expect(harness.model.stripCells.last?.accessibilityLabel == "2번째 사진, 올리는 중")
    }

    @Test(
        "V16 (SET-01 V1) 권한 띠 → \"기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요\" / 앱 전체 문자열 글자와 카탈로그에 \"복습 알림\" 0번. 대조군: 훑은 글자 100개 넘음"
    )
    func settingsUseTodaySentenceNotificationName() throws {
        #expect(SettingsModel.permissionBannerText == "기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요")

        var found: [String] = []
        var literalCount = 0
        for file in try MovedCopy.swiftFiles(in: "Chaekmeokja") {
            let literals = CopySupport.literals(in: try MovedCopy.read(file)).map(\.text)
            literalCount += literals.count
            found += literals.filter { $0.contains("복습 알림") }.map { "\(file): \($0)" }
        }
        #expect(found == [])
        #expect(try MovedCopy.catalogKeys(containing: "복습 알림").isEmpty)
        #expect(literalCount > 100)
    }

    @Test(
        "V17 (SEO-155 V6) Features/ 아래 .swift(Push 폴더 빼고) → \"인터넷에 연결되어 있지 않아요\" 글자가 나오는 파일 0개, SignIn 폴더도 0개, ErrorText.offline이 그 글자(카탈로그 error.offline). 대조군: 훑은 파일 20개 이상"
    )
    func offlineCopyOnlyInErrorText() throws {
        let offline = "인터넷에 연결되어 있지 않아요"
        let files = try MovedCopy.swiftFiles(in: "Chaekmeokja/Features")
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        var signInHits: [String] = []
        for path in files {
            let source = try MovedCopy.read(path)
            guard source.contains(offline) else { continue }
            if path.hasPrefix("Chaekmeokja/Features/SignIn/") {
                signInHits.append(path)
            } else if !path.hasPrefix("Chaekmeokja/Features/Push/") {
                offenders.append(path)
            }
        }
        #expect(offenders.isEmpty, "글자를 직접 적었다: \(offenders)")
        #expect(signInHits.isEmpty, "SignIn 폴더에 글자를 직접 적었다: \(signInHits)")

        #expect(ErrorText.offline == offline)
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["error.offline"] == [offline])
    }
}
