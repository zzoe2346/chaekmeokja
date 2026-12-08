import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct CountsAndLinesTests {
    @Test(
        "LIB-05 V7 책 지우기 409 BOOK_HAS_OPEN_SESSION → 알림 제목 \"지금 이 책으로 독서하고 있어요\", 본문 \"독서를 끝낸 뒤에 지울 수 있어요\". 대조군: 500 → 알림 없음, \"지우지 못했어요. 다시 해 주세요\""
    )
    func openSessionAlertWording() async throws {
        let openAPI = FakeBookEditAPI(deletes: [BookEditFixtures.openSession])
        let open = BookEditHarness(bookEditAPI: openAPI)
        await open.model.onAppear()
        open.model.startDelete()
        await open.model.confirmDelete()

        #expect(openAPI.deleteCalls == ["bk_1"])
        let alert = try #require(open.model.openSessionAlert)
        #expect(alert.title == "지금 이 책으로 독서하고 있어요")
        #expect(alert.message == "독서를 끝낸 뒤에 지울 수 있어요")

        // 대조군: 500
        let failAPI = FakeBookEditAPI(deletes: [
            APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")
        ])
        let fail = BookEditHarness(bookEditAPI: failAPI)
        await fail.model.onAppear()
        fail.model.startDelete()
        await fail.model.confirmDelete()

        #expect(failAPI.deleteCalls == ["bk_1"])
        #expect(fail.model.openSessionAlert == nil)
        #expect(fail.model.deleteError == "지우지 못했어요. 다시 해 주세요")
    }
}
