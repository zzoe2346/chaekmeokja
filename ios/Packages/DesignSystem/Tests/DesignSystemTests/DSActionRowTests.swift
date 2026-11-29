import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct DSActionRowTests {
    private let copy = DSActionRow.Copy(markDone: "해봤어요로 표시", markedDone: "해봤어요")

    @Test(
        "SEO-202 V3 DSActionRow 해본 것 → 제목 inkSecondary, 줄 긋기, 체크 라벨 markedDone. 대조군: 해볼 것 → 제목 ink, 줄 안 그음, 라벨 markDone. 메타 색은 둘 다 inkTertiary"
    )
    func doneAndTodoParts() {
        let done = DSActionRow(
            title: "하루 10분 쓰기",
            isDone: true,
            source: DSActionRow.Source("질문은 오래 남는다"),
            leadingMeta: "11월 8일",
            trailingMeta: "지어낸 책",
            copy: copy,
            onToggle: {},
            onOpen: {}
        ).parts
        #expect(done.titleColor == .inkSecondary)
        #expect(done.isStruck)
        #expect(done.toggleLabel == "해봤어요")
        #expect(done.metaColor == .inkTertiary)

        let todo = DSActionRow(
            title: "하루 10분 쓰기",
            isDone: false,
            source: DSActionRow.Source("지어낸 책", isSentence: false),
            copy: copy
        ).parts
        #expect(todo.titleColor == .ink)
        #expect(!todo.isStruck)
        #expect(todo.toggleLabel == "해봤어요로 표시")
        #expect(todo.metaColor == .inkTertiary)
    }
}
