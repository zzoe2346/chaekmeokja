import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 개발 도구의 "독서부터 결산까지 한 번에"(`-screen reading -state fullFlow`). 가짜 서버가 마치기를 받아 해보기로 보낸다.
@MainActor
@Suite
struct ScreenFullFlowTests {
    @Test(
        "AI-ASK V5 -screen reading -state fullFlow → 독서 중으로 열림, 마치기 응답이 .action. 대조군: -state standard → 마치기가 실패한다"
    )
    func fullFlowCompletesReview() async throws {
        let launch = ScreenLaunch(.reading, state: .fullFlow)
        await launch.open()
        #expect(launch.appModel.presentedSession == .reading(sessionId: ScreenLaunch.sessionId))
        let next = try await launch.appModel.reviewSaveAPI.completeReview(
            sessionId: ScreenLaunch.sessionId, idempotencyKey: "fake-key")
        #expect(next == .action)

        // 대조군: 다른 상태는 마치기를 받지 않는다.
        let standard = ScreenLaunch(.reading)
        await standard.open()
        await #expect(throws: APIError.self) {
            _ = try await standard.appModel.reviewSaveAPI.completeReview(
                sessionId: ScreenLaunch.sessionId, idempotencyKey: "fake-key")
        }
    }
}
