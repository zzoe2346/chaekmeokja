import Foundation
import Testing

/// 독서 취소의 문구와 연결. 띄워 보는 도구가 없어 앱 소스와 카탈로그 값으로 본다.
/// 동작(확인, 닫힘, 큐 지우기)은 `ReadingCancelTests`가 화면 모델로 본다.
@Suite
struct ReadingCancelSourceTests {
    private static let readingView = "Chaekmeokja/Features/Reading/ReadingView.swift"
    private static let sessionFlowView = "Chaekmeokja/Features/Session/SessionFlowView.swift"

    @Test(
        "카탈로그 → ko 값에 \"이 독서 취소\"가 든 키 1개"
    )
    func moreMenuHasOneDestructiveCancel() throws {
        #expect(try MovedCopy.catalogKeys(containing: "이 독서 취소").count == 1)
    }

    @Test(
        "NavigationStack으로 감싼 ReadingView → interactiveDismissDisabled(는 모두 조건 없는 .interactiveDismissDisabled(). 대조군: 같은 셈이 ReviewView의 .interactiveDismissDisabled() 1번 이상"
    )
    func systemGestureStillBlocked() throws {
        let view = try MovedCopy.code(Self.readingView)
        let review = try MovedCopy.code("Chaekmeokja/Features/Review/ReviewView.swift")

        let all = MovedCopy.count(of: "interactiveDismissDisabled(", in: view)
        let unconditional =
            MovedCopy.count(of: ".interactiveDismissDisabled()", in: view)
            + MovedCopy.count(of: ".interactiveDismissDisabled(true)", in: view)
        // 조건이 붙은 것(쓸어 닫기가 열리는 갈래)은 없다.
        #expect(all == unconditional)

        // 대조군
        #expect(MovedCopy.count(of: ".interactiveDismissDisabled()", in: review) >= 1)
    }

    @Test(
        "SEO-181 SessionFlowView의 ReadingModel( → cancelAPI: 있음(NoSessionCancelAPI 아님), onCancelled: 있고 appModel.dismissSession(). 대조군: 같은 식에 onNotFound: 있음"
    )
    func sessionFlowWiresCancel() throws {
        let flow = try MovedCopy.code(Self.sessionFlowView)
        let calls = MovedCopy.calls(named: "ReadingModel", in: flow)
        try #require(calls.count >= 1)
        let call = calls[0]

        #expect(MovedCopy.count(of: "cancelAPI:", in: call) >= 1)
        #expect(MovedCopy.count(of: "NoSessionCancelAPI", in: call) == 0)
        #expect(MovedCopy.count(of: "onCancelled:", in: call) >= 1)
        let onCancelled = try #require(MovedCopy.block(after: "onCancelled:", in: call))
        #expect(onCancelled.contains("appModel.dismissSession()"))

        // 대조군
        #expect(MovedCopy.count(of: "onNotFound:", in: call) >= 1)
    }
}
