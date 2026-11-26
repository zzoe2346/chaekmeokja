import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 화면 전체 불러오기 실패의 한 모양(SEO-171). 뷰를 탐색하지 않고 `errorState.parts`로 보이는 값과 누를 곳을 본다.
@MainActor
@Suite
struct LoadFailedStateTests {
    @Test(
        """
        SEO-171 V3 LoadFailedState 제목만 다른 두 화면 → 둘 다 본문 잠시 뒤에 다시 해 주세요, 버튼 다시 해 보기, \
        다시 해 보기를 누르면 onRetry 1번. 대조군: 빈 화면 DSEmptyState에는 누를 곳 값이 없음
        """
    )
    func everyLoadFailureHasSameBodyAndButton() throws {
        var retries = 0
        let book = LoadFailedState(title: "책을 불러오지 못했어요", onRetry: { retries += 1 }).errorState.parts
        #expect(book.title == "책을 불러오지 못했어요")
        #expect(book.message == "잠시 뒤에 다시 해 주세요")
        #expect(book.retry.title == "다시 해 보기")
        #expect(book.retry.isEnabled == true)
        #expect(book.systemImage == "exclamationmark.triangle")
        #expect(book.secondary == nil)

        #expect(retries == 0)
        book.retry.perform()
        #expect(retries == 1)

        let actions = LoadFailedState(title: "해보기를 불러오지 못했어요", onRetry: {}).errorState.parts
        #expect(actions.title == "해보기를 불러오지 못했어요")
        #expect(actions.message == "잠시 뒤에 다시 해 주세요")
        #expect(actions.retry.title == "다시 해 보기")

        // 대조군: 같은 셈이 에러 상태에서는 누를 곳을 찾고, 빈 화면에서는 찾지 못한다.
        #expect(Self.partActions(in: book).count >= 1)
        let empty = DSEmptyState(title: "아직 남긴 문장이 없어요", detail: "찍으면 여기 모여요", systemImage: "text.quote").parts
        #expect(empty.title == "아직 남긴 문장이 없어요")
        #expect(empty.detail == "찍으면 여기 모여요")
        #expect(empty.systemImage == "text.quote")
        #expect(Self.partActions(in: empty).isEmpty)
        #expect(Self.partActions(in: empty).contains { $0.title == "다시 해 보기" } == false)
    }

    @Test(
        """
        SEO-171 V8 오늘의 문장처럼 secondary 닫기를 넘긴 LoadFailedState → 버튼 다시 해 보기와 닫기, \
        닫기를 누르면 닫기 동작 1번이고 onRetry 0번 / 다시 해 보기를 누르면 onRetry 1번이고 닫기 0번
        """
    )
    func secondaryActionStaysSeparate() throws {
        var retries = 0
        var closes = 0
        let parts = LoadFailedState(
            title: "문장을 불러오지 못했어요",
            secondary: DSPartAction(title: "닫기", perform: { closes += 1 }),
            onRetry: { retries += 1 }
        ).errorState.parts
        #expect(parts.message == "잠시 뒤에 다시 해 주세요")
        #expect(parts.retry.title == "다시 해 보기")
        let close = try #require(parts.secondary)
        #expect(close.title == "닫기")

        close.perform()
        #expect(closes == 1)
        #expect(retries == 0)

        parts.retry.perform()
        #expect(retries == 1)
        #expect(closes == 1)
    }

    @Test(
        """
        SEO-171 V12 시작 실패 LoadFailedState 제목 launch.failed.title, wifi.slash → 제목 연결하지 못했어요, \
        그림 wifi.slash, 본문과 버튼은 다른 화면과 같음
        """
    )
    func launchFailureKeepsItsTitle() {
        var retries = 0
        let parts = LoadFailedState(
            title: String(localized: .launchFailedTitle), systemImage: "wifi.slash", onRetry: { retries += 1 }
        ).errorState.parts
        #expect(parts.title == "연결하지 못했어요")
        #expect(parts.systemImage == "wifi.slash")
        #expect(parts.message == "잠시 뒤에 다시 해 주세요")
        #expect(parts.retry.title == "다시 해 보기")
        parts.retry.perform()
        #expect(retries == 1)
    }

    /// 값 안에 든 누를 곳(`DSPartAction`, `DSPartAction?`)들.
    private static func partActions(in value: Any) -> [DSPartAction] {
        Mirror(reflecting: value).children.compactMap { child in
            if let action = child.value as? DSPartAction { return action }
            if let optional = child.value as? DSPartAction?, let action = optional { return action }
            return nil
        }
    }
}
