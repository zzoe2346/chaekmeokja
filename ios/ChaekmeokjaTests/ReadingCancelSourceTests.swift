import Foundation
import Testing

/// 독서 취소(SEO-181)의 화면 배치와 연결. 띄워 보는 도구가 없어 앱 소스와 카탈로그 값으로 본다.
/// 동작(확인, 닫힘, 큐 지우기)은 `ReadingCancelTests`가 화면 모델로 본다.
@Suite
struct ReadingCancelSourceTests {
    private static let readingView = "Chaekmeokja/Features/Reading/ReadingView.swift"
    private static let sessionFlowView = "Chaekmeokja/Features/Session/SessionFlowView.swift"

    /// 그 식에 쓰인 카탈로그 심볼의 ko 값.
    private static func values(in expression: String, _ symbols: [String: [String]]) -> [String] {
        MovedCopy.usedValues(in: expression, symbols: symbols)
    }

    @Test(
        "SEO-181 ReadingView 오른쪽 위(.topBarTrailing) 툴바 → Menu 1개(\"더 보기\", ellipsis), 그 안 Button 1개: role .destructive, \"이 독서 취소\", xmark.circle, cancelTapped(). 대조군: \"찍기\"(openCamera)·\"독서 끝\"(endReading) 버튼은 메뉴 밖에 그대로"
    )
    func moreMenuHasOneDestructiveCancel() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code(Self.readingView)

        #expect(MovedCopy.count(of: "NavigationStack", in: view) == 1)
        let trailing = MovedCopy.calls(named: "ToolbarItem", in: view).filter { $0.contains(".topBarTrailing") }
        try #require(trailing.count == 1)
        let menus = MovedCopy.calls(named: "Menu", in: view)
        try #require(menus.count == 1)
        let menu = menus[0]
        #expect(trailing[0].contains(menu))
        #expect(MovedCopy.count(of: "\"ellipsis\"", in: menu) == 1)
        #expect(Self.values(in: menu, symbols).contains("더 보기"))

        let items = MovedCopy.calls(named: "Button", in: menu)
        try #require(items.count == 1)
        #expect(items[0].contains("role: .destructive"))
        #expect(Self.values(in: items[0], symbols).contains("이 독서 취소"))
        #expect(MovedCopy.count(of: "\"xmark.circle\"", in: items[0]) == 1)
        #expect(items[0].contains("cancelTapped()"))
        #expect(try MovedCopy.catalogKeys(containing: "이 독서 취소").count == 1)

        // 대조군: 찍기·독서 끝은 메뉴 밖 버튼으로 남는다.
        let buttons = MovedCopy.calls(named: "Button", in: view)
        let camera = buttons.filter { $0.contains("model.openCamera()") }
        #expect(camera.count == 1)
        #expect(camera.allSatisfy { Self.values(in: $0, symbols).contains("찍기") && !menu.contains($0) })
        let end = buttons.filter {
            $0.contains("model.endReading()") && Self.values(in: $0, symbols).contains("독서 끝")
        }
        #expect(!end.isEmpty)
        #expect(end.allSatisfy { !menu.contains($0) })
    }

    @Test(
        "SEO-181 ReadingView 확인 알림 → 제목 \"이 독서를 취소할까요?\" 1번, showsCancelConfirm·cancelConfirmMessage, \"취소하고 지우기\"(.destructive, confirmCancel()) 1개, \"계속 읽기\"(.cancel, keepReading()) 1개 / 오류 알림 → cancelErrorMessage, dismissCancelError()"
    )
    func confirmAndErrorAlerts() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code(Self.readingView)

        #expect(MovedCopy.shownCount(of: "이 독서를 취소할까요?", in: view, symbols: symbols) == 1)
        #expect(DSSource.wordCount(of: "showsCancelConfirm", in: view) >= 1)
        #expect(DSSource.wordCount(of: "cancelConfirmMessage", in: view) >= 1)

        let buttons = MovedCopy.calls(named: "Button", in: view)
        let destroy = buttons.filter { Self.values(in: $0, symbols).contains("취소하고 지우기") }
        try #require(destroy.count == 1)
        #expect(destroy[0].contains("role: .destructive"))
        #expect(destroy[0].contains("confirmCancel()"))
        let keep = buttons.filter { Self.values(in: $0, symbols).contains("계속 읽기") }
        try #require(keep.count == 1)
        #expect(keep[0].contains("role: .cancel"))
        #expect(keep[0].contains("keepReading()"))

        #expect(DSSource.wordCount(of: "cancelErrorMessage", in: view) >= 1)
        #expect(DSSource.wordCount(of: "dismissCancelError", in: view) >= 1)
    }

    @Test(
        "SEO-181 NavigationStack으로 감싼 ReadingView → interactiveDismissDisabled 1줄이고 조건 없는 .interactiveDismissDisabled(), Menu 1개. 대조군: 같은 셈이 ReviewView의 .interactiveDismissDisabled() 1번"
    )
    func systemGestureStillBlocked() throws {
        let view = try MovedCopy.code(Self.readingView)
        let review = try MovedCopy.code("Chaekmeokja/Features/Review/ReviewView.swift")

        #expect(MovedCopy.count(of: "NavigationStack", in: view) == 1)
        #expect(MovedCopy.calls(named: "Menu", in: view).count == 1)
        #expect(MovedCopy.count(of: "interactiveDismissDisabled(", in: view) == 1)
        #expect(MovedCopy.count(of: ".interactiveDismissDisabled()", in: view) == 1)

        // 대조군
        #expect(MovedCopy.count(of: ".interactiveDismissDisabled()", in: review) == 1)
    }

    @Test(
        "SEO-181 SessionFlowView의 ReadingModel( → cancelAPI: 1번(NoSessionCancelAPI 아님), onCancelled: 1번이고 appModel.dismissSession(). 대조군: 같은 식에 onNotFound: 1번"
    )
    func sessionFlowWiresCancel() throws {
        let flow = try MovedCopy.code(Self.sessionFlowView)
        let calls = MovedCopy.calls(named: "ReadingModel", in: flow)
        try #require(calls.count == 1)
        let call = calls[0]

        #expect(MovedCopy.count(of: "cancelAPI:", in: call) == 1)
        #expect(MovedCopy.count(of: "NoSessionCancelAPI", in: call) == 0)
        #expect(MovedCopy.count(of: "onCancelled:", in: call) == 1)
        let onCancelled = try #require(MovedCopy.block(after: "onCancelled:", in: call))
        #expect(onCancelled.contains("appModel.dismissSession()"))

        // 대조군
        #expect(MovedCopy.count(of: "onNotFound:", in: call) == 1)
    }
}
