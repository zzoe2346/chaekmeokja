import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// Debug 실행 인자 `-screen <화면> -state <상태>`로 같은 화면을 다른 가짜 데이터로 여는 것(SEO-222).
@MainActor
@Suite
struct ScreenStateTests {
    /// 열린 세션의 되짚어 보기 응답(서버 쪽 사진).
    private static func review(_ launch: ScreenLaunch) async throws -> SessionReview {
        let fetch = try await launch.appModel.reviewAPI.review(sessionId: ScreenLaunch.sessionId, ifNoneMatch: nil)
        let fresh: SessionReview? = if case .fresh(let review, _) = fetch { review } else { nil }
        return try #require(fresh)
    }

    /// 상태를 연 뒤 되짚어 보기 화면이 떠 있는지.
    private static func expectReviewPresented(_ launch: ScreenLaunch) {
        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.presentedSession == .review(sessionId: ScreenLaunch.sessionId))
    }

    // MARK: V1 -state 읽기와 기본 상태

    @Test("SEO-222 V1 -screen review -state lowOcr → 화면은 review, 상태는 lowOcr. -screen 인자는 -state가 붙어도 그대로 읽힌다")
    func stateArgumentParses() {
        let arguments = ["Chaekmeokja", "-screen", "review", "-state", "lowOcr"]
        #expect(Screen(arguments: arguments) == .review)
        #expect(ScreenState(arguments: arguments) == .lowOcr)

        let reversed = ["Chaekmeokja", "-state", "empty", "-screen", "library"]
        #expect(Screen(arguments: reversed) == .library)
        #expect(ScreenState(arguments: reversed) == .empty)
    }

    @Test("SEO-222 V1 -state가 없거나, 값이 없거나, 모르는 이름이면 → standard")
    func missingStateIsStandard() {
        #expect(ScreenState(arguments: ["Chaekmeokja", "-screen", "review"]) == .standard)
        #expect(ScreenState(arguments: ["Chaekmeokja", "-screen", "review", "-state"]) == .standard)
        #expect(ScreenState(arguments: ["Chaekmeokja", "-screen", "review", "-state", "nothing"]) == .standard)
        #expect(ScreenState(arguments: []) == .standard)
    }

    @Test("SEO-222 V1 ScreenState의 case마다 -state <case>로 그 상태가 읽힌다", arguments: ScreenState.allCases)
    func everyStateParses(state: ScreenState) {
        #expect(ScreenState(arguments: ["Chaekmeokja", "-screen", "review", "-state", state.rawValue]) == state)
    }

    @Test("SEO-222 V1 ScreenLaunch를 상태 없이 만들면 → standard, -screen review는 지금처럼 다 읽은 사진뿐이다")
    func launchWithoutStateIsStandard() async throws {
        let launch = ScreenLaunch(.review)
        #expect(launch.state == .standard)
        await launch.open()

        Self.expectReviewPresented(launch)
        let review = try await Self.review(launch)
        #expect(review.photos.count >= 2)
        #expect(review.photos.allSatisfy { $0.status == .ready })
    }

    @Test("SEO-222 V1 실행 인자 그대로 같은 -screen review를 -state lowOcr로 열면 → 못 읽은 사진이 있는 다른 가짜. 대조군: -state 없음 → 못 읽은 사진 없음")
    func sameScreenDifferentFake() async throws {
        let withState = ["Chaekmeokja", "-screen", "review", "-state", "lowOcr"]
        let lowOcr = ScreenLaunch(try #require(Screen(arguments: withState)), state: ScreenState(arguments: withState))
        await lowOcr.open()

        let plain = ["Chaekmeokja", "-screen", "review"]
        let standard = ScreenLaunch(try #require(Screen(arguments: plain)), state: ScreenState(arguments: plain))
        await standard.open()

        #expect(lowOcr.state == .lowOcr)
        #expect(standard.state == .standard)
        Self.expectReviewPresented(lowOcr)
        Self.expectReviewPresented(standard)
        let lowOcrPhotos = try await Self.review(lowOcr).photos
        let standardPhotos = try await Self.review(standard).photos
        #expect(lowOcrPhotos.contains { $0.status == .lowOcr })
        #expect(!standardPhotos.contains { $0.status == .lowOcr })
    }

    // MARK: V3 되짚어 보기 상태

    @Test("SEO-222 V3 -screen review -state mixedDigesting → 되짚어 보기에 다 읽은 사진과 읽는 중(processing) 사진이 함께 있다")
    func reviewMixedDigesting() async throws {
        let launch = ScreenLaunch(.review, state: .mixedDigesting)
        await launch.open()

        #expect(launch.state == .mixedDigesting)
        Self.expectReviewPresented(launch)
        let review = try await Self.review(launch)
        #expect(review.photos.contains { $0.status == .ready })
        #expect(review.photos.contains { $0.status == .processing })
    }

    @Test("SEO-222 V3 -screen review -state lowOcr → 되짚어 보기에 못 읽은(lowOcr) 사진과 다 읽은 사진이 함께 있다")
    func reviewLowOcr() async throws {
        let launch = ScreenLaunch(.review, state: .lowOcr)
        await launch.open()

        #expect(launch.state == .lowOcr)
        Self.expectReviewPresented(launch)
        let review = try await Self.review(launch)
        #expect(review.photos.contains { $0.status == .lowOcr })
        #expect(review.photos.contains { $0.status == .ready })
    }

    @Test(
        "SEO-222 V3 -screen review -state uploading → 서버 사진 1장(다 읽음) + 기기 큐에서 올리는 중 2장. 대조군: standard는 큐에 그 세션 사진이 없다"
    )
    func reviewUploading() async throws {
        let launch = ScreenLaunch(.review, state: .uploading)
        await launch.open()

        #expect(launch.state == .uploading)
        Self.expectReviewPresented(launch)
        let review = try await Self.review(launch)
        #expect(review.photos.count == 1)
        #expect(review.photos.first?.status == .ready)
        let queue = try #require(launch.appModel.uploadQueue)
        let pending = await queue.pendingCount(sessionId: ScreenLaunch.sessionId)
        #expect(pending == 2)

        let standard = ScreenLaunch(.review)
        await standard.open()
        if let standardQueue = standard.appModel.uploadQueue {
            let standardPending = await standardQueue.pendingCount(sessionId: ScreenLaunch.sessionId)
            #expect(standardPending == 0)
        }
    }

    @Test("SEO-222 V3 -screen review -state allDigesting → 사진이 있고 모두 읽는 중(processing 또는 queued)이다")
    func reviewAllDigesting() async throws {
        let launch = ScreenLaunch(.review, state: .allDigesting)
        await launch.open()

        #expect(launch.state == .allDigesting)
        Self.expectReviewPresented(launch)
        let review = try await Self.review(launch)
        #expect(!review.photos.isEmpty)
        #expect(review.photos.allSatisfy { $0.status == .processing || $0.status == .queued })
    }

    // MARK: V3 서재 상태

    @Test("SEO-222 V3 -screen library -state empty → 서재 탭, 읽는 책 0권. 대조군: standard → 책 있음")
    func libraryEmpty() async throws {
        let launch = ScreenLaunch(.library, state: .empty)
        await launch.open()

        #expect(launch.state == .empty)
        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.selectedTab == .library)
        let library = try await launch.appModel.libraryAPI.library()
        #expect(library.readingBooks.isEmpty)
        #expect(library.readingBookTotal == 0)

        let standard = ScreenLaunch(.library)
        await standard.open()
        let full = try await standard.appModel.libraryAPI.library()
        #expect(!full.readingBooks.isEmpty)
        #expect(full.readingBookTotal > 0)
    }

    @Test("SEO-222 V3 -screen library -state failed → 서재 탭, 서재 불러오기가 실패한다. 대조군: standard → 불러온다")
    func libraryFailed() async throws {
        let launch = ScreenLaunch(.library, state: .failed)
        await launch.open()

        #expect(launch.state == .failed)
        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.selectedTab == .library)
        await #expect(throws: (any Error).self) {
            _ = try await launch.appModel.libraryAPI.library()
        }

        let standard = ScreenLaunch(.library)
        await standard.open()
        await #expect(throws: Never.self) {
            _ = try await standard.appModel.libraryAPI.library()
        }
    }

    // MARK: V3 독서 중, 책 추가, 해보기 탭

    @Test(
        "SEO-222 V3 -screen reading -state photoLimit → 독서 중 화면, 큐의 사진 1장. sendPhotoLimit() → 등록 409 PHOTO_LIMIT_REACHED로 그 세션의 한도 알림이 오고 사진이 큐에서 빠진다",
        .timeLimit(.minutes(1))
    )
    func readingPhotoLimit() async throws {
        let launch = ScreenLaunch(.reading, state: .photoLimit)
        await launch.open()

        #expect(launch.state == .photoLimit)
        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.presentedSession == .reading(sessionId: ScreenLaunch.sessionId))
        let queue = try #require(launch.appModel.uploadQueue)
        let before = await queue.pendingCount(sessionId: ScreenLaunch.sessionId)
        #expect(before == 1)

        // 먼저 구독하고 보낸다. 오지 않으면 시간 한도로 끝난다.
        let stream = await queue.photoLimitReached()
        launch.sendPhotoLimit()
        var reached: String?
        for await sessionId in stream {
            reached = sessionId
            break
        }

        #expect(reached == ScreenLaunch.sessionId)
        let after = await queue.pendingCount(sessionId: ScreenLaunch.sessionId)
        #expect(after == 0)
    }

    @Test(
        "SEO-222 V3 -screen bookAdd -state duplicate → 책 추가 시트에 제목, \"이미 서재에 있는 책이에요\", \"책 보기\". 대조군: standard → 빈 제목, 안내 없음"
    )
    func bookAddDuplicate() async {
        let launch = ScreenLaunch(.bookAdd, state: .duplicate)
        await launch.open()

        #expect(launch.state == .duplicate)
        #expect(launch.content == .sheet(.bookAdd))
        #expect(launch.appModel.state == .main)
        let sheet = launch.bookAddModel
        #expect(!sheet.title.isEmpty)
        #expect(sheet.message == "이미 서재에 있는 책이에요")
        #expect(sheet.duplicateBookId != nil)
        #expect(sheet.showsOpenDuplicate)

        let standard = ScreenLaunch(.bookAdd)
        await standard.open()
        #expect(standard.bookAddModel.title.isEmpty)
        #expect(standard.bookAddModel.message == nil)
        #expect(standard.bookAddModel.duplicateBookId == nil)
        #expect(!standard.bookAddModel.showsOpenDuplicate)
    }

    @Test("SEO-222 V3 -screen actions -state deletedToast → 앱 루트의 해보기 탭, 목록에 act_1 없음, 띠 \"해보기를 지웠어요\"와 실행 취소")
    func actionsDeletedToast() async throws {
        let launch = ScreenLaunch(.actions, state: .deletedToast)
        await launch.open()

        #expect(launch.state == .deletedToast)
        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.selectedTab == .actions)
        let list = try #require(launch.actionListModel)
        #expect(list.phase == .loaded)
        #expect(!list.todoRows.isEmpty)
        #expect(!list.todoRows.map(\.id).contains("act_1"))
        #expect(list.bannerText == "해보기를 지웠어요")
        #expect(list.canUndo)
    }
}
