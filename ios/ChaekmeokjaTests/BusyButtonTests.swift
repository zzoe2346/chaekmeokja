import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 1초 넘게 걸리는 주 버튼의 글자 옆 돌림표(SEO-231 V9). 화면은 이 값을 `DSBusyLabel(_:isBusy:)`에 넘긴다.
/// 정한 버튼: 책 추가 "추가하고 독서 시작", 서재 첫 책 카드의 떠 있는 "추가하고 독서 시작", 계정 지우기 "계속"(V8).
@Suite
@MainActor
struct BusyButtonTests {
    @Test(
        "SEO-231 V9 책 추가 \"추가\"를 누르고 POST /books 응답 전 → isBusy true, 추가 꺼짐, 201 뒤 false. 대조군: 누르기 전 false / 연결 실패 뒤 false, 문구 \"인터넷에 연결되어 있지 않아요\"",
        .timeLimit(.minutes(1))
    )
    func bookAddIsBusyWhileAdding() async throws {
        let gate = UploadGate()
        let api = GatedBookAddAPI(base: FakeBookAddAPI(.success(BookAddFixtures.book)), gate: gate)
        let sheet = BookAddModel(bookAddAPI: api, titleMaxLength: 100, authorMaxLength: 100)
        sheet.title = "데미안"

        // 대조군: 누르기 전
        #expect(sheet.isBusy == false)

        let adding = Task { await sheet.add() }
        await gate.arrival()

        #expect(sheet.isBusy == true)
        #expect(sheet.canAdd == false)

        gate.open()
        await adding.value

        #expect(sheet.isBusy == false)
        #expect(sheet.didFinish == true)

        // 대조군: 실패해도 돌림표가 남지 않는다
        let failingGate = UploadGate()
        let failing = BookAddModel(
            bookAddAPI: GatedBookAddAPI(base: FakeBookAddAPI(.failure(BookAddFixtures.offline)), gate: failingGate),
            titleMaxLength: 100, authorMaxLength: 100)
        failing.title = "데미안"
        let failingAdd = Task { await failing.add() }
        await failingGate.arrival()
        #expect(failing.isBusy == true)
        failingGate.open()
        await failingAdd.value

        #expect(failing.isBusy == false)
        #expect(failing.message == "인터넷에 연결되어 있지 않아요")
    }

    @Test(
        "SEO-231 V9 시작 모드 책 추가, 201 뒤 POST /sessions 응답 전 → isBusy true, 세션 201 뒤 false, 세션 \"se_new\". 대조군: 누르기 전 false",
        .timeLimit(.minutes(1))
    )
    func bookAddIsBusyWhileStartingSession() async throws {
        let gate = UploadGate()
        let sessionAPI = GatedSessionStartAPI(base: FakeSessionStartAPI(.started(sessionId: "se_new")), gate: gate)
        let started = StartedSessionRecorder()
        let sheet = BookAddModel(
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            titleMaxLength: 100,
            authorMaxLength: 100,
            mode: .addAndStart,
            sessionStartAPI: sessionAPI,
            onStarted: { id in started.record(id) }
        )
        sheet.title = "데미안"
        #expect(sheet.isBusy == false)

        let adding = Task { await sheet.add() }
        await gate.arrival()

        #expect(sheet.isBusy == true)

        gate.open()
        await adding.value

        #expect(sheet.isBusy == false)
        #expect(sessionAPI.base.bookIds == ["bk_7"])
        #expect(started.ids == ["se_new"])
    }

}
