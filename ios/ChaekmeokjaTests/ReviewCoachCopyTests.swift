import Foundation
import Testing

/// 예시 책 체험 안내 문구를 카탈로그 ko 값으로 본다.
@Suite
struct ReviewCoachCopyTests {
    @Test(
        "카탈로그 coach.review.done.body(마지막 안내) → \"예시 책에 문장 3개가 남아요.\", \"모두 예시 책에 남아요\"가 든 값 0개"
    )
    func lastTipSaysThreeSentences() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["coach.review.done.body"] == ["예시 책에 문장 3개가 남아요."])
        #expect(try MovedCopy.catalogKeys(containing: "모두 예시 책에 남아요").isEmpty)
    }

    @Test(
        "카탈로그 ko 값에 \"이제 내 책도 이렇게 고르면 돼요\" 0개. 대조군: 같은 읽기로 \"AI가 고른 문장도 있어요\"가 든 값 1개 이상"
    )
    func finishedNoticeIsGone() throws {
        #expect(try MovedCopy.catalogKeys(containing: "이제 내 책도 이렇게 고르면 돼요").isEmpty)

        // 대조군
        #expect(try MovedCopy.catalogKeys(containing: "AI가 고른 문장도 있어요").count >= 1)
    }
}
