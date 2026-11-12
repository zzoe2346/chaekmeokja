import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookDetailStartTests {
    private typealias Fixtures = BookDetailFixtures
    private typealias Waiting = BookDetailStartWaiting

    @Test(
        "LIB-07 V1 읽는 중인 책 → \"이 책으로 독서 시작\", 켜짐 / 다 읽은 책 → \"다시 읽기 시작\", 켜짐. 대조군: 불러오기 전, 500, 404 → 꺼짐"
    )
    func titleAndEnabledFollowBook() async throws {
        let reading = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))))
        await reading.model.onAppear()

        #expect(reading.model.startReadingTitle == "이 책으로 독서 시작")
        #expect(reading.model.canStartReading == true)

        let finished = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .finished))))
        await finished.model.onAppear()

        #expect(finished.model.startReadingTitle == "다시 읽기 시작")
        #expect(finished.model.canStartReading == true)

        // 대조군: 불러오기 전
        let loading = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))))
        #expect(loading.model.phase == .loading)
        #expect(loading.model.canStartReading == false)

        // 대조군: 불러오기 500
        let failed = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.failure(BookPickerFixtures.serverError)))
        await failed.model.onAppear()
        #expect(failed.model.phase == .failed)
        #expect(failed.model.canStartReading == false)

        // 대조군: 불러오기 404
        let gone = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.failure(Fixtures.notFound)))
        await gone.model.onAppear()
        #expect(gone.model.phase == .notFound)
        #expect(gone.model.canStartReading == false)
    }

    @Test(
        "LIB-07 V2 읽는 중인 책 bk_1에서 시작, 201 ses_new → startSession(bookId: \"bk_1\") 1번, presentSession(.reading(ses_new)) 1번, 문구 없음"
    )
    func startsSessionForThisBook() async throws {
        let harness = BookDetailStartHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_1", status: .reading))),
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "ses_new"))
        )
        await harness.model.onAppear()

        await harness.model.startReading()

        #expect(harness.sessionStartAPI.bookIds == ["bk_1"])
        #expect(harness.presented.routes == [.reading(sessionId: "ses_new")])
        #expect(harness.model.startReadingError == nil)
    }

    @Test("LIB-07 V3 시작이 alreadyOpen(ses_open) → presentSession(.reading(ses_open)) 1번, 문구 없음")
    func alreadyOpenOpensThatSession() async throws {
        let harness = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            sessionStartAPI: FakeSessionStartAPI(
                .failure(SessionStartError.alreadyOpen(sessionId: "ses_open")))
        )
        await harness.model.onAppear()

        await harness.model.startReading()

        #expect(harness.presented.routes == [.reading(sessionId: "ses_open")])
        #expect(harness.model.startReadingError == nil)
    }

    @Test(
        "LIB-07 V4 응답 전 시작 두 번 → startSession 1번, presentSession 1번, 요청 중 꺼짐. 대조군: 첫 번째 연결 실패 뒤 다시 → startSession 2번, 그 사이 \"인터넷에 연결되어 있지 않아요\""
    )
    func startTwiceSendsOnce() async throws {
        let heldAPI = FakeSessionStartAPI(holdFirst: true, .started(sessionId: "ses_new"))
        let harness = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            sessionStartAPI: heldAPI
        )
        await harness.model.onAppear()

        let first = Task { await harness.model.startReading() }
        await Waiting.until { heldAPI.callCount == 1 }
        #expect(harness.model.canStartReading == false)

        let second = Task { await harness.model.startReading() }
        await Waiting.settle()
        #expect(heldAPI.callCount == 1)

        heldAPI.release()
        await first.value
        await second.value

        #expect(heldAPI.callCount == 1)
        #expect(harness.presented.routes.count == 1)

        // 대조군: 실패 뒤 다시 누르면 다시 간다
        let retryAPI = FakeSessionStartAPI(
            .failure(BookPickerFixtures.offline), .started(sessionId: "ses_new"))
        let retry = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            sessionStartAPI: retryAPI
        )
        await retry.model.onAppear()

        await retry.model.startReading()
        #expect(retryAPI.callCount == 1)
        #expect(retry.model.startReadingError == "인터넷에 연결되어 있지 않아요")

        await retry.model.startReading()
        #expect(retryAPI.callCount == 2)
    }

    @Test(
        "LIB-07 V5 시작 404 → 찾을 수 없음 화면, presentSession 0번 / 500 → \"잠시 뒤에 다시 해 주세요\", 화면 그대로, presentSession 0번"
    )
    func startFailures() async throws {
        let gone = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            sessionStartAPI: FakeSessionStartAPI(.failure(BookPickerFixtures.notFound))
        )
        await gone.model.onAppear()

        await gone.model.startReading()

        #expect(gone.model.phase == .notFound)
        #expect(gone.presented.routes.isEmpty)

        let broken = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            sessionStartAPI: FakeSessionStartAPI(.failure(BookPickerFixtures.serverError))
        )
        await broken.model.onAppear()

        await broken.model.startReading()

        #expect(broken.model.startReadingError == "잠시 뒤에 다시 해 주세요")
        #expect(broken.model.phase == .loaded)
        #expect(broken.presented.routes.isEmpty)
    }

    @Test(
        "LIB-07 V6 다 읽은 책에서 시작 201 → 세션 닫힘 → GET /books/{id} 합 2번, 칩 \"읽는 중\", \"이 책으로 독서 시작\". 대조군: 닫힘 전 → \"다 읽음\", 1번"
    )
    func sessionCloseReloadsBook() async throws {
        let harness = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(Fixtures.book(status: .finished)),
                .success(Fixtures.book(status: .reading))
            ),
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "ses_new"))
        )
        await harness.model.onAppear()

        await harness.model.startReading()

        // 대조군: 세션이 닫히기 전
        #expect(harness.model.statusChipText == "다 읽음")
        #expect(harness.bookDetailAPI.calls.count == 1)

        await harness.model.sessionDidClose()

        #expect(harness.bookDetailAPI.calls.count == 2)
        #expect(harness.model.statusChipText == "읽는 중")
        #expect(harness.model.startReadingTitle == "이 책으로 독서 시작")
    }

    @Test(
        "LIB-07 V7 상태 바꾸기, 책 고치기, 지우기 응답 전 → 시작 꺼짐 / 시작 응답 전 → 메뉴 꺼짐. 대조군: 끝난 뒤 → 시작 켜짐, 메뉴 켜짐"
    )
    func otherRequestsDisableStart() async throws {
        // 상태 바꾸기
        let statusAPI = HeldBookUpdateAPI(.success(Fixtures.book(status: .finished)))
        let status = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            bookEditAPI: statusAPI
        )
        await status.model.onAppear()

        let toggling = Task { await status.model.toggleBookStatus() }
        await Waiting.until { statusAPI.updateCount == 1 }
        #expect(status.model.canStartReading == false)

        statusAPI.release()
        await toggling.value
        #expect(status.model.canStartReading == true)
        #expect(status.model.isMenuEnabled == true)

        // 책 고치기
        let editAPI = HeldBookUpdateAPI(.success(Fixtures.book(title: "새 제목", status: .reading)))
        let edit = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            bookEditAPI: editAPI
        )
        await edit.model.onAppear()
        edit.model.startEditing()
        edit.model.editTitle = "새 제목"

        let saving = Task { await edit.model.saveEdit() }
        await Waiting.until { editAPI.updateCount == 1 }
        #expect(edit.model.canStartReading == false)

        editAPI.release()
        await saving.value
        #expect(edit.model.canStartReading == true)
        #expect(edit.model.isMenuEnabled == true)

        // 지우기(실패 응답으로 끝냄)
        let deleteAPI = FakeBookEditAPI(deletes: [BookPickerFixtures.serverError], holdDeletes: true)
        let delete = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            bookEditAPI: deleteAPI
        )
        await delete.model.onAppear()
        delete.model.startDelete()

        let deleting = Task { await delete.model.confirmDelete() }
        await Waiting.until { deleteAPI.deleteCalls.count == 1 }
        #expect(delete.model.canStartReading == false)

        deleteAPI.releaseDeletes()
        await deleting.value
        #expect(delete.model.canStartReading == true)
        #expect(delete.model.isMenuEnabled == true)

        // 시작 요청 중 → 메뉴 꺼짐
        let startAPI = FakeSessionStartAPI(holdFirst: true, .started(sessionId: "ses_new"))
        let start = BookDetailStartHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(status: .reading))),
            sessionStartAPI: startAPI
        )
        await start.model.onAppear()

        let starting = Task { await start.model.startReading() }
        await Waiting.until { startAPI.callCount == 1 }
        #expect(start.model.isMenuEnabled == false)

        startAPI.release()
        await starting.value
        #expect(start.model.isMenuEnabled == true)
        #expect(start.model.canStartReading == true)
    }
}
