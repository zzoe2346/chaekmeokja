import DesignSystem
import SwiftUI
import Testing

/// 빈 화면, 에러, 로딩 상태 컴포넌트(SEO-171). 문구는 앱이 넘긴다. 뷰를 탐색하지 않고 `parts`로 본다.
@MainActor
@Suite
struct DSStateViewsTests {
    @Test(
        """
        SEO-171 V1 컴포넌트 보기 → DSEmptyState, DSErrorState, DSLoadingState 묶음이 file DSStateViews로 있고 \
        칸이 1개 이상씩. 대조군: 없는 컴포넌트 이름은 묶음 없음
        """
    )
    func gallerySectionsExist() throws {
        let sections = ComponentGallery.sections
        for component in ["DSEmptyState", "DSErrorState", "DSLoadingState"] {
            let section = try #require(sections.first { $0.component == component }, "\(component) 묶음 없음")
            #expect(section.file == "DSStateViews", "\(component)")
            #expect(!section.cells.isEmpty, "\(component)")
        }
        #expect(sections.first { $0.component == "DSNotAStateView" } == nil)
        _ = DSLoadingState()
    }

    @Test(
        """
        SEO-171 V6 DSErrorState → 넘긴 제목, 본문, 버튼 이름 그대로, 기본 그림 exclamationmark.triangle, secondary nil, \
        버튼을 누르면 onRetry 1번 / secondary를 누르면 그 동작 1번, onRetry 0번
        """
    )
    func errorStatePartsAndTaps() throws {
        var retries = 0
        let parts = DSErrorState(
            title: "책을 불러오지 못했어요", message: "잠시 뒤에 다시 해 주세요", retryTitle: "다시 해 보기",
            onRetry: { retries += 1 }
        ).parts
        #expect(parts.title == "책을 불러오지 못했어요")
        #expect(parts.message == "잠시 뒤에 다시 해 주세요")
        #expect(parts.retry.title == "다시 해 보기")
        #expect(parts.systemImage == "exclamationmark.triangle")
        #expect(parts.secondary == nil)
        #expect(retries == 0)
        parts.retry.perform()
        #expect(retries == 1)

        var closes = 0
        var otherRetries = 0
        let withClose = DSErrorState(
            title: "가", message: "나", retryTitle: "다", systemImage: "wifi.slash",
            secondary: DSPartAction(title: "닫기", perform: { closes += 1 }),
            onRetry: { otherRetries += 1 }
        ).parts
        #expect(withClose.systemImage == "wifi.slash")
        let close = try #require(withClose.secondary)
        #expect(close.title == "닫기")
        close.perform()
        #expect(closes == 1)
        #expect(otherRetries == 0)
    }

    @Test(
        """
        SEO-171 V7 DSEmptyState → 넘긴 제목, 설명, 그림 그대로이고 설명 없이 만들면 detail nil, \
        actions를 넘겨도 parts에 누를 곳 값 없음. 대조군: DSErrorState parts에는 누를 곳 값이 있음
        """
    )
    func emptyStateHasNoRetry() {
        let parts = DSEmptyState(title: "아직 해볼 것이 없어요", detail: "문장을 남기면 제안해요", systemImage: "checklist")
            .parts
        #expect(parts.title == "아직 해볼 것이 없어요")
        #expect(parts.detail == "문장을 남기면 제안해요")
        #expect(parts.systemImage == "checklist")
        #expect(Self.partActionCount(in: parts) == 0)

        let bare = DSEmptyState(title: "빈 제목", systemImage: "tray").parts
        #expect(bare.detail == nil)

        let withActions = DSEmptyState(title: "아직 남긴 문장이 없어요", systemImage: "text.quote") {
            Button("서재로 가기") {}
        }.parts
        #expect(withActions.title == "아직 남긴 문장이 없어요")
        #expect(Self.partActionCount(in: withActions) == 0)

        let error = DSErrorState(title: "가", message: "나", retryTitle: "다", onRetry: {}).parts
        #expect(Self.partActionCount(in: error) >= 1)
    }

    /// 값 안에 든 `DSPartAction`(옵셔널 포함) 수.
    private static func partActionCount(in value: Any) -> Int {
        Mirror(reflecting: value).children.filter { child in
            if child.value is DSPartAction { return true }
            if let optional = child.value as? DSPartAction?, optional != nil { return true }
            return false
        }.count
    }
}
