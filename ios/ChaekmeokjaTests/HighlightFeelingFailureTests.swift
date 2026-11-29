import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 상세 "내 감상" 저장 실패와 늦은 응답(SEO-207). 실패하면 화면 값을 마지막으로 서버가 확정한 값으로 되돌리고 알린다.
@Suite
@MainActor
struct HighlightFeelingFailureTests {
    private typealias Fixtures = FeelingFixtures

    @Test(
        "SEO-207 V19 감상(2, [위로], \"처음 감상\")에서 울림 5 PUT 실패 → 2로 되돌림, 오류 알림 / 감정 감탄 실패 → [comfort] / 한 줄 감상 실패 → \"처음 감상\". 대조군: 다시 울림 5 성공 → 5, 서버 5, 알림 없음",
        .timeLimit(.minutes(1))
    )
    func failureRevertsToSavedValues() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(feeling: Fixtures.feeling(rating: 2, emotions: [.comfort], memo: "처음 감상")))
        let harness = HighlightFeelingHarness(server: server)
        await harness.model.onAppear()
        let model = harness.model
        #expect(!model.isFeelingErrorPresented)

        // 울림: 응답 전에는 고른 값, 실패하면 되돌림.
        server.failFeeling(call: 1, Fixtures.offline)
        server.hold(.feeling, call: 1)
        let rating = Task { await model.selectRating(5) }
        await server.arrival(.feeling, calls: 1)
        #expect(model.feelingRating == 5)
        // DataStore는 응답으로만 고친다.
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == 2)
        server.release(.feeling, call: 1)
        await rating.value

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 5, emotions: [.comfort], memo: "처음 감상")])
        #expect(model.feelingRating == 2)
        #expect(model.feelingEmotions == [.comfort])
        #expect(model.feelingMemo == "처음 감상")
        #expect(model.isFeelingErrorPresented)
        #expect(!(model.feelingError ?? "").isEmpty)
        model.isFeelingErrorPresented = false

        // 감정
        server.failFeeling(call: 2, Fixtures.validationFailed)
        await model.toggleEmotion(.awe)

        #expect(
            server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 2, emotions: [.comfort, .awe], memo: "처음 감상"))
        #expect(model.feelingEmotions == [.comfort])
        #expect(model.isFeelingErrorPresented)
        model.isFeelingErrorPresented = false

        // 한 줄 감상
        server.failFeeling(call: 3, Fixtures.serverError)
        model.setFeelingMemo("고친 감상")
        await model.saveFeelingMemo()

        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 2, emotions: [.comfort], memo: "고친 감상"))
        #expect(model.feelingMemo == "처음 감상")
        #expect(model.isFeelingErrorPresented)
        #expect(server.serverFeeling(id: "hl_1") == Fixtures.feeling(rating: 2, emotions: [.comfort], memo: "처음 감상"))
        model.isFeelingErrorPresented = false

        // 대조군: 실패 뒤 다시 하면 저장된다.
        await model.selectRating(5)

        #expect(server.callCount(.feeling) == 4)
        #expect(model.feelingRating == 5)
        #expect(server.serverFeeling(id: "hl_1")?.rating == 5)
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == 5)
        #expect(!model.isFeelingErrorPresented)
    }

    @Test(
        "SEO-207 V20 울림 5 저장 뒤 한 줄 감상을 고치는 중 울림 1 PUT 실패 → PUT은 화면 세 칸(1, [], \"저장 안 한 감상\"), 세 칸 모두 마지막 확정 값 5·[]·\"처음 감상\"으로. 대조군: 처음 연 값 2가 아님"
    )
    func failureRevertsAllThreeToLastConfirmed() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(feeling: Fixtures.feeling(rating: 2, emotions: [], memo: "처음 감상")))
        let harness = HighlightFeelingHarness(server: server)
        await harness.model.onAppear()
        let model = harness.model
        await model.selectRating(5)
        #expect(server.serverFeeling(id: "hl_1")?.rating == 5)

        model.setFeelingMemo("저장 안 한 감상")
        server.failFeeling(call: 2, Fixtures.offline)
        await model.selectRating(1)

        #expect(
            server.feelingCalls == [
                FeelingCall(id: "hl_1", rating: 5, emotions: [], memo: "처음 감상"),
                FeelingCall(id: "hl_1", rating: 1, emotions: [], memo: "저장 안 한 감상"),
            ])
        #expect(model.feelingRating == 5)
        #expect(model.feelingRating != 2)
        #expect(model.feelingEmotions == [])
        #expect(model.feelingMemo == "처음 감상")
        #expect(model.isFeelingErrorPresented)
    }

    @Test(
        "SEO-207 V21 울림 3 PUT이 멈춘 사이 울림 5 PUT이 먼저 끝남 → 늦게 온 3 응답이 덮지 않아 화면·DataStore 5. 대조군: 새로 열면(GET) 5",
        .timeLimit(.minutes(1))
    )
    func lateResponseDoesNotOverwrite() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let harness = HighlightFeelingHarness(server: server)
        await harness.model.onAppear()
        let model = harness.model
        server.hold(.feeling, call: 1)

        let first = Task { await model.selectRating(3) }
        await server.arrival(.feeling, calls: 1)
        #expect(model.feelingRating == 3)

        await model.selectRating(5)
        #expect(model.feelingRating == 5)
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == 5)

        server.release(.feeling, call: 1)
        await first.value

        #expect(
            server.feelingCalls == [
                FeelingCall(id: "hl_1", rating: 3, emotions: [], memo: ""),
                FeelingCall(id: "hl_1", rating: 5, emotions: [], memo: ""),
            ])
        #expect(model.feelingRating == 5)
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == 5)
        #expect(!model.isFeelingErrorPresented)

        let fresh = harness.openFresh()
        await fresh.onAppear()
        #expect(fresh.feelingRating == 5)
    }
}
