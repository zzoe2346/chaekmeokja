import Foundation
import Testing

@testable import Chaekmeokja

/// 스캔과 세션은 탭 위 전체 화면 하나다. 스캔 → 문장 고르기는 닫혔다 다시 뜨지 않는다.
@MainActor
@Suite
struct ScanCoverTests {
    @Test(
        "스캔을 열고 문장 고르기(se_1)로 끝내면 → 전체 화면은 그대로(id 같음) 내용만 세션 되짚어 보기로 바뀌고 스캔은 nil. 대조군: 사진 없이 닫으면 전체 화면이 닫힌다(nil)"
    )
    func scanFinishKeepsCover() async throws {
        let harness = DataStoreAppHarness()
        defer { harness.tearDown() }
        let app = harness.model
        await app.start()
        try #require(app.state == .main)

        app.openScan(camera: ScreenCameraAccess(), keepsCameraSetup: true)
        let scan = try #require(app.scan)
        #expect(app.cover == .scan(scan))
        let coverId = try #require(app.cover?.id)

        app.closeScan(then: .review(sessionId: "se_1"))

        #expect(app.scan == nil)
        #expect(app.cover == .session(.review(sessionId: "se_1")))
        #expect(app.cover?.id == coverId)

        // 대조군: 세션을 닫고 다시 스캔을 열어 사진 없이 닫으면 전체 화면이 닫힌다.
        app.dismissSession()
        #expect(app.cover == nil)
        app.openScan(camera: ScreenCameraAccess(), keepsCameraSetup: true)
        #expect(app.scan != nil)
        app.closeScan(then: nil)
        #expect(app.cover == nil)
    }
}
