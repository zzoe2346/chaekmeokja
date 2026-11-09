import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct AccountDeleteEventOrderTests {
    @Test(
        """
        SET-05 V28 실제 앱처럼 갱신 실패 이벤트(.loggedOut)가 먼저 와 큐를 내린 뒤 DELETE /me가 loggedOut → \
        안 올라간 사진 3장도 지워짐, .signIn
        """
    )
    func loggedOutEventBeforeDeletionStillClearsPhotos() async throws {
        let harness = try await AccountDeleteHarness.make(deleteResults: [.failure(.loggedOut)])
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        try #require(harness.remainingPhotoCount == 3)
        let model = harness.model.makeAccountDeleteModel()
        await model.requestDelete()

        // APIService가 갱신 실패로 내는 이벤트가 삭제 결과보다 먼저 온다
        harness.model.handle(.loggedOut)
        await harness.settle()
        try #require(harness.model.uploadQueue == nil)
        try #require(harness.remainingPhotoCount == 3)

        await model.confirmDelete()
        await harness.settle()

        #expect(harness.remainingPhotoCount == 0)
        #expect(harness.tokenStore.load() == nil)
        #expect(harness.model.state == .signIn)
    }
}
