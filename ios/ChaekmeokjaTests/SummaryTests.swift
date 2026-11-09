import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 완료 요약(S11): 불러오기, 숫자 표기, 해보기 묶음, 실패, 확인.
@MainActor
@Suite
struct SummaryTests {
    @Test("ACT-05 V22 요약 화면은 요약 1번, 세션 뒤 그 책을 부르고 책 제목을 보인다. 책을 못 받으면 제목 줄만 없다")
    func loadsSummaryAndBookTitle() async throws {
        let harness = SummaryHarness()

        await harness.model.onAppear()

        #expect(harness.summaryAPI.calls == ["se_1"])
        #expect(harness.log.count("GET /sessions/se_1/summary") == 1)
        #expect(harness.sessionAPI.calls == ["se_1"])
        #expect(harness.bookDetailAPI.calls == ["bk_7"])
        let sessionIndex = try #require(harness.log.index(of: "GET /sessions/se_1"))
        let bookIndex = try #require(harness.log.index(of: "GET /books/bk_7"))
        #expect(sessionIndex < bookIndex)
        #expect(harness.model.phase == .loaded)
        #expect(harness.model.bookTitle == "요약 화면의 책")
        #expect(harness.model.titleText == "오늘 먹은 문장 3개")

        let noBook = SummaryHarness(book: [.failure(SummaryFixtures.serverError)])
        await noBook.model.onAppear()

        #expect(noBook.bookDetailAPI.calls == ["bk_7"])
        #expect(noBook.model.phase == .loaded)
        #expect(noBook.model.bookTitle == nil)
        #expect(noBook.model.titleText == "오늘 먹은 문장 3개")
        #expect(noBook.model.readTimeText == "58분")
        #expect(noBook.model.photoCountText == "4장")
        #expect(noBook.model.savedCountText == "3개")
        #expect(noBook.model.statusTitle == nil)
        #expect(noBook.closes.notices.isEmpty)

        let noSession = SummaryHarness(session: [.failure(SummaryFixtures.offline)])
        await noSession.model.onAppear()

        #expect(noSession.bookDetailAPI.calls.isEmpty)
        #expect(noSession.model.phase == .loaded)
        #expect(noSession.model.bookTitle == nil)
        #expect(noSession.model.titleText == "오늘 먹은 문장 3개")
        #expect(noSession.model.readTimeText == "58분")
        #expect(noSession.model.statusTitle == nil)
        #expect(noSession.closes.notices.isEmpty)
    }

    @Test("ACT-05 V23 요약의 숫자와 저장한 해보기 2개가 보인다")
    func showsSummaryNumbersAndActions() async {
        let actions = [SummaryFixtures.savedAction(1), SummaryFixtures.savedAction(2)]
        let harness = await SummaryHarness.loaded(
            SummaryFixtures.summary(readSeconds: 3480, photoCount: 4, savedCount: 3, actions: actions))

        #expect(harness.model.phase == .loaded)
        #expect(harness.model.titleText == "오늘 먹은 문장 3개")
        #expect(harness.model.readTimeText == "58분")
        #expect(harness.model.photoCountText == "4장")
        #expect(harness.model.savedCountText == "3개")
        #expect(harness.model.showsActions)
        #expect(harness.model.actionCountText == "2개")
        #expect(harness.model.actions.map(\.content) == ["저장한 해보기 1", "저장한 해보기 2"])
        #expect(harness.model.actions.map(\.id) == ["ac_1", "ac_2"])
    }

    @Test("ACT-05 V24 읽은 시간 59초는 1분 미만, 60초 1분, 3600초 1시간, 3720초 1시간 2분")
    func formatsReadTime() async {
        let underMinute = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 59))
        let oneMinute = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 60))
        let oneHour = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 3600))
        let hourAndMinutes = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 3720))

        #expect(underMinute.model.readTimeText == "1분 미만")
        #expect(oneMinute.model.readTimeText == "1분")
        #expect(oneHour.model.readTimeText == "1시간")
        #expect(hourAndMinutes.model.readTimeText == "1시간 2분")
    }

    @Test("ACT-05 V25 저장한 문장 0개, 해보기 없음이면 마친 제목만 보이고 해보기 묶음과 안내가 없다")
    func showsFinishedTitleWithoutActions() async {
        let harness = await SummaryHarness.loaded(SummaryFixtures.summary(savedCount: 0, actions: []))

        #expect(harness.model.phase == .loaded)
        #expect(harness.model.titleText == "오늘의 독서를 마쳤어요")
        #expect(harness.model.showsActions == false)
        #expect(harness.model.actions.isEmpty)
    }

    @Test("ACT-05 V26 요약 404면 닫히며 서재 문구, 500이면 실패 문구이고 확인으로 닫힌다")
    func handlesSummaryFailures() async {
        let missing = SummaryHarness(summary: [.failure(SummaryFixtures.notFound)])
        await missing.model.onAppear()

        #expect(missing.closes.notices == ["독서를 찾지 못했어요"])

        let broken = SummaryHarness(summary: [.failure(SummaryFixtures.serverError)])
        await broken.model.onAppear()

        #expect(broken.model.phase == .failed)
        #expect(broken.model.statusTitle == "요약을 불러오지 못했어요")
        #expect(broken.closes.notices.isEmpty)

        broken.model.confirm()

        #expect(broken.closes.notices == [nil])
    }

    @Test("ACT-05 V27 확인을 누르면 세션 화면이 닫히고 서재 문구가 없다")
    func confirmClosesWithoutNotice() async {
        let harness = await SummaryHarness.loaded(
            SummaryFixtures.summary(actions: [SummaryFixtures.savedAction(1)]))
        #expect(harness.closes.notices.isEmpty)

        harness.model.confirm()

        #expect(harness.closes.notices == [nil])
    }
}
