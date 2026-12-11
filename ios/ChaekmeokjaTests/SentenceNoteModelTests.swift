import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 탭 쇼츠 감상 버튼의 한 줄 감상 시트.
@Suite
@MainActor
struct SentenceNoteModelTests {
    private typealias Fixtures = FeelingFixtures

    @Test("울림 4의 문장에 감상 쓰기 → 상세 먼저 받고 PUT 1번(울림 4 그대로, memo), 목록 감상도 바뀜. 대조군: 바꾼 것 없이 저장 → PUT 0번")
    func writeNoteKeepsRating() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(feeling: Fixtures.feeling(rating: 4, emotions: [], memo: "")))
        let store = Fixtures.store(server)
        let model = SentenceNoteModel(id: "hl_1", store: store, memoMaxLength: 500)
        #expect(model.phase == .loading)

        await model.onAppear()
        #expect(model.phase == .loaded)
        #expect(model.hasSavedNote == false)
        #expect(server.callCount(.detail) == 1)

        // 대조군: 쓰지 않고 저장하면 보내지 않는다.
        #expect(await model.save())
        #expect(server.callCount(.feeling) == 0)

        model.setText("작은 게 쌓인다")
        #expect(model.canSave)
        #expect(await model.save())

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 4, emotions: [], memo: "작은 게 쌓인다")])
        #expect(store.highlight(id: "hl_1")?.feelingNote == "작은 게 쌓인다")
        #expect(model.hasSavedNote)
    }

    @Test("울림을 고른 적 없는 문장에 감상만 저장 → 빈 별, PUT의 울림 nil. 대조군: 별 3을 고르고 저장 → 울림 3")
    func noteOnlyLeavesRatingEmpty() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let store = Fixtures.store(server)
        let model = SentenceNoteModel(id: "hl_1", store: store, memoMaxLength: 500)
        await model.onAppear()
        #expect(model.rating == nil)

        model.setText("감상만")
        #expect(await model.save())
        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: nil, emotions: [], memo: "감상만"))
        #expect(store.highlight(id: "hl_1")?.feeling?.rating == nil)

        // 대조군: 별을 고르면 그 단계로 보낸다.
        let next = SentenceNoteModel(id: "hl_1", store: store, memoMaxLength: 500)
        next.selectRating(3)
        #expect(next.canSave)
        #expect(await next.save())
        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 3, emotions: [], memo: "감상만"))
    }

    @Test("감상 저장 실패 → save false, 입력 칸 아래 오류 문구, 쓴 글은 저장 전 값으로. 대조군: 다시 쓰고 저장 → true")
    func saveFailureShowsError() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        server.failFeeling(call: 1, Fixtures.serverError)
        let store = Fixtures.store(server)
        let model = SentenceNoteModel(id: "hl_1", store: store, memoMaxLength: 500)
        await model.onAppear()

        model.setText("첫 감상")
        #expect(await model.save() == false)
        #expect(model.saveError != nil)

        model.setText("다시 쓴 감상")
        #expect(model.saveError == nil)
        #expect(await model.save())
        #expect(store.highlight(id: "hl_1")?.feelingNote == "다시 쓴 감상")
    }
}
