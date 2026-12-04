import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 제안을 먼저 묻는 것은 되짚어 보기 마치기 뒤뿐이다. 서재 "이어서 하기"로 연 해보기는 묻지 않는다.
@MainActor
@Suite
struct SessionActionAsksFirstTests {
    @Test(
        "AI-ASK V3 되짚어 보기에서 .action으로 감 → actionAsksFirst 참. 대조군: 서재에서 .action으로 바로 엶 → 거짓, 되짚어 보기에서 .summary로 감 → 거짓"
    )
    func asksOnlyAfterReview() {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let app = SignedInLibraryHarness(defaults: defaults.defaults, directory: directory.url).model

        app.presentSession(.review(sessionId: "se_1"))
        app.routeSession(.action(sessionId: "se_1"))
        #expect(app.presentedSession == .action(sessionId: "se_1"))
        #expect(app.actionAsksFirst)

        // 대조군: 서재 "이어서 하기"는 이미 받은 제안이라 묻지 않는다.
        app.dismissSession()
        app.presentSession(.action(sessionId: "se_2"))
        #expect(app.presentedSession == .action(sessionId: "se_2"))
        #expect(!app.actionAsksFirst)

        // 대조군: 되짚어 보기에서 독서 끝으로 바로 가면 묻지 않는다.
        app.dismissSession()
        app.presentSession(.review(sessionId: "se_3"))
        app.routeSession(.summary(sessionId: "se_3"))
        #expect(!app.actionAsksFirst)
    }
}
