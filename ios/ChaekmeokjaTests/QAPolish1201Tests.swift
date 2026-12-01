import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// QA 12-01 화면 다듬기(SEO-256): 책 고르기 다 읽은 책 접기, 서재 책 추가 +, 목록 감상 줄, 감상 저장 뒤 목록 바로 바뀜.
@Suite
@MainActor
struct QAPolish1201Tests {
    @Test(
        "SEO-256 V1 책 고르기 다 읽은 책을 펼친 뒤 collapseFinished → 접힘, 펼침 줄 \"23권 보기\". 대조군: 펼친 동안 줄 이름 \"접기\""
    )
    func pickerFinishedCollapses() async throws {
        let harness = BookPickerHarness(
            booksAPI: FakeBookListAPI(
                reading: [
                    BookPage(items: BookPickerFixtures.readingBooks(count: 2, firstLastReadAt: nil), nextCursor: nil)
                ],
                finished: [
                    BookPage(items: BookPickerFixtures.finishedBooks(from: 1, count: 20), nextCursor: "c1")
                ]
            ),
            finishedBookCount: 23
        )
        await harness.model.onAppear()
        #expect(harness.model.finishedToggleText == "23권 보기")

        await harness.model.expandFinished()

        // 대조군: 펼친 동안은 "접기"
        #expect(harness.model.isFinishedExpanded == true)
        #expect(harness.model.finishedToggleText == "접기")

        harness.model.collapseFinished()

        #expect(harness.model.isFinishedExpanded == false)
        #expect(harness.model.finishedToggleText == "23권 보기")
    }

    @Test(
        "SEO-256 V2 서재 addBookFromShelf → 책 추가 시트(더하기만 모드 add), 책 고르기 없음. 대조군: 책 없는 서재 독서 시작 → addAndStart"
    )
    func shelfPlusOpensBookAdd() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerLibraryHarness(
            library: LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 0),
            directory: directory.url
        )
        await harness.model.onAppear()

        harness.model.addBookFromShelf()

        #expect(harness.model.isBookAddPresented == true)
        #expect(harness.model.isBookPickerPresented == false)
        let bookAdd = try #require(harness.model.bookAdd)
        #expect(bookAdd.mode == .add)

        // 대조군: 같은 빈 서재의 독서 시작은 시작 모드
        let control = BookPickerLibraryHarness(
            library: LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 0),
            directory: directory.url
        )
        await control.model.onAppear()
        control.model.startReading()
        #expect(try #require(control.model.bookAdd).mode == .addAndStart)
    }

    @Test(
        "SEO-256 V3 목록 감상 rating 4, [comfort, resolve] → 점 4, \"새겨짐\", [\"위로\", \"결심\"]. 대조군: 감상 없음·울림과 감정 둘 다 없음 → nil"
    )
    func listFeelingContent() {
        let content = MySentencesModel.feeling(HighlightFeelingBrief(rating: 4, emotions: [.comfort, .resolve]))

        #expect(content == FeelingLine.Content(rating: 4, levelName: "새겨짐", emotions: ["위로", "결심"]))
        // 대조군
        #expect(MySentencesModel.feeling(nil) == nil)
        #expect(MySentencesModel.feeling(HighlightFeelingBrief(rating: nil, emotions: [])) == nil)
        #expect(
            MySentencesModel.feeling(HighlightFeelingBrief(rating: nil, emotions: [.question]))
                == FeelingLine.Content(rating: nil, levelName: nil, emotions: ["의문"]))
    }

    @Test(
        "SEO-256 V4 감정 6개를 칩 2개만 보이게 나누기 → 앞 2개와 +4. 대조군: 6개 다 → 남은 수 0"
    )
    func feelingChipsSplit() {
        let emotions = ["위로", "깨달음", "공감", "설렘", "감탄", "반성"]

        let two = FeelingLine.split(emotions, shown: 2)
        #expect(two.shown == ["위로", "깨달음"])
        #expect(two.rest == 4)

        // 대조군
        let all = FeelingLine.split(emotions, shown: 6)
        #expect(all.shown == emotions)
        #expect(all.rest == 0)
    }

    @Test(
        "SEO-256 V5 감상 저장(3, [awe, resolve]) → 목록이 읽는 store.highlight(id:)의 feeling이 바로 그 값, GET 더 0번. 대조군: 저장 전 nil"
    )
    func savedFeelingReachesListHighlight() async throws {
        let server = FeelingFakeHighlightServer(FeelingFixtures.detail())
        let store = FeelingFixtures.store(server)
        _ = try await store.loadHighlight(id: "hl_1")
        let detailsBefore = server.callCount(.detail)

        // 대조군: 감상을 남기기 전
        #expect(store.highlight(id: "hl_1")?.feeling == nil)

        _ = try await store.saveHighlightFeeling(id: "hl_1", rating: 3, emotions: [.awe, .resolve], memo: "다시")

        #expect(store.highlight(id: "hl_1")?.feeling == HighlightFeelingBrief(rating: 3, emotions: [.awe, .resolve]))
        #expect(server.callCount(.detail) == detailsBefore)
    }

    @Test(
        "SEO-256 V7 -screen용 상세 가짜(answersRequestedID) detail(hl_9) → id hl_9, 글은 넣은 상세. 대조군: 기본 가짜 → 넣은 상세 id hl_1"
    )
    func screenDetailFakeAnswersRequestedID() async throws {
        let fixture = HighlightDetailFixtures.detail(id: "hl_1", text: "작은 습관이 큰 차이를 만든다")
        let screenFake = FakeHighlightDetailAPI(detail: .success(fixture), answersRequestedID: true)

        let opened = try await screenFake.detail(id: "hl_9")

        #expect(opened.id == "hl_9")
        #expect(opened.text == "작은 습관이 큰 차이를 만든다")
        // 대조군: 테스트가 쓰는 기본 가짜는 넣은 값 그대로
        let plain = try await FakeHighlightDetailAPI(detail: .success(fixture)).detail(id: "hl_9")
        #expect(plain.id == "hl_1")
    }
}
