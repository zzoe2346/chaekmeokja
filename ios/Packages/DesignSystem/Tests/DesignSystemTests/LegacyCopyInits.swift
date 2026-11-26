import DesignSystem
import SwiftUI

// SEO-172에서 DS 컴포넌트가 화면 문구를 갖지 않게 되며 지운 옛 init을, 머지된 DS 테스트가 그대로 부르게 하는 준비.
// 넘기는 문구는 옛 컴포넌트가 갖던 글자 그대로다(머지된 테스트가 그 글자를 기대한다).

extension WarningCard {
    init(
        kind: Kind,
        disabledSecondaries: Set<Secondary> = [],
        onPrimary: @escaping @MainActor () -> Void,
        onSecondary: @escaping @MainActor (Secondary) -> Void
    ) {
        self.init(
            kind: kind,
            copy: Self.legacyCopy(kind),
            disabledSecondaries: disabledSecondaries,
            onPrimary: onPrimary,
            onSecondary: onSecondary
        )
    }

    static func legacyCopy(_ kind: Kind) -> Copy {
        let secondaryTitles: [Secondary: String] = [
            .useAsIs: "그대로 쓰기",
            .typeManually: "직접 입력하기",
            .skip: "건너뛰기",
        ]
        switch kind {
        case .blurry:
            return Copy(
                title: "흐리게 찍혔어요", message: "다시 찍을까요?", primaryTitle: "다시 찍기",
                secondaryTitles: secondaryTitles)
        case .unreadable:
            return Copy(
                title: "글자를 잘 읽지 못했어요", message: "사진이 흐려서 표시한 문장을 찾지 못했어요. 어떻게 할까요?",
                primaryTitle: "다시 찍기", secondaryTitles: secondaryTitles)
        }
    }
}

extension ActionCard {
    init(
        phrase: String, sourceSentence: String, isSelected: Bool?, onToggle: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            header: "오늘 해볼 것",
            phrase: phrase,
            sourceSentences: [sourceSentence],
            isSelected: isSelected,
            copy: Copy(edit: "문구 고치기", selected: "선택됨", unselected: "선택 안 됨"),
            onToggle: onToggle
        )
    }
}

extension SelectRow {
    init(
        sentences: [String],
        isSelected: Bool,
        onToggle: @escaping @MainActor () -> Void,
        onSplit: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            sentences: sentences,
            isSelected: isSelected,
            copy: Self.legacyCopy(count: sentences.count),
            onToggle: onToggle,
            onCut: { _ in onSplit() }
        )
    }

    static func accessibilityText(sentences: [String], isSelected: Bool) -> String {
        accessibilityText(sentences: sentences, isSelected: isSelected, copy: legacyCopy(count: sentences.count))
    }

    static func legacyCopy(count: Int) -> Copy {
        Copy(
            selected: "선택됨",
            unselected: "선택 안 됨",
            bundleLabel: count >= 2 ? "\(count)문장 묶음" : nil,
            split: "나누기"
        )
    }
}

extension SentenceCard {
    init(
        header: String? = nil,
        text: String,
        source: String,
        timeText: String,
        placement: Placement,
        onShowAll: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            header: header,
            text: text,
            source: Optional(source),
            timeText: timeText,
            placement: placement,
            showAllTitle: "모두 보기",
            onShowAll: onShowAll
        )
    }
}

extension PhotoCell where Thumbnail == AnyView {
    init(
        thumbnail: Image?, page: Int?, order: Int, hint: String, onTap: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            thumbnail: thumbnail,
            pageText: page.map { "\($0)쪽" } ?? "쪽 모름",
            orderText: "\(order)번째 사진",
            hint: hint,
            onTap: onTap
        )
    }
}

extension ProgressBanner {
    init(done: Int, total: Int) {
        self.init(
            done: done,
            total: total,
            title: "소화 중",
            countText: { total, shown in "\(total)장 중 \(shown)장" }
        )
    }
}
