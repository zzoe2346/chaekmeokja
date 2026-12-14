import CoreGraphics
import DesignSystem
import Observation

/// 예시 책 되짚어 보기 위 코치마크 7단계(온보딩 Review 보드). 각 단계는 사용자가 직접 해야 넘어간다.
/// 단계는 되짚어 보기 화면 모델의 상태를 보고 넘긴다(`observe(...)`). 건너뛰기와 닫기는 없다. 끝까지 하면 마치기로 나간다.
@MainActor
@Observable
final class ReviewCoach {
    enum Step: Int, CaseIterable {
        /// 표시한 문장 카드를 눌러 보기.
        case marked
        /// 울림 별 고르기.
        case stars
        /// AI 추천 문장 담기.
        case ai
        /// 바로 붙은 두 문장(표시한 문장과 AI 추천)을 하나로 묶기.
        case merge
        /// 방금 묶은 문장을 다시 나누기. 그래서 문장이 따로 남는다.
        case split
        /// 표시도 추천도 없는 문장 고르기. 펼침 줄을 펴고, 펼친 목록에서 맨 문장 하나를 누른다.
        /// 표시해야만 고를 수 있는 앱으로 보이지 않게 한다.
        case other
        /// 완료 누르기.
        case done

        /// 화면의 단계 수("n / 7").
        var number: Int { rawValue + 1 }

        static let total = allCases.count

        /// 비출 자리의 이름. 화면이 같은 이름으로 자리를 알린다(`ReviewCoach.Anchor`).
        var anchor: Anchor {
            switch self {
            case .marked: .marked
            case .stars: .stars
            case .ai: .ai
            case .merge: .merge
            case .split: .marked
            case .other: .others
            case .done: .done
            }
        }

        var title: String {
            switch self {
            case .marked: String(localized: .coachReviewMarkedTitle)
            case .stars: String(localized: .coachReviewStarsTitle)
            case .ai: String(localized: .coachReviewAiTitle)
            case .merge: String(localized: .coachReviewMergeTitle)
            case .split: String(localized: .coachReviewSplitTitle)
            case .other: String(localized: .coachReviewOtherTitle)
            case .done: String(localized: .coachReviewDoneTitle)
            }
        }

        var message: String {
            switch self {
            case .marked: String(localized: .coachReviewMarkedBody)
            case .stars: String(localized: .coachReviewStarsBody)
            case .ai: String(localized: .coachReviewAiBody)
            case .merge: String(localized: .coachReviewMergeBody)
            case .split: String(localized: .coachReviewSplitBody)
            case .other: String(localized: .coachReviewOtherBody)
            case .done: String(localized: .coachReviewDoneBody)
            }
        }
    }

    enum Anchor: Hashable {
        /// `others`: "이 페이지의 다른 문장" 펼침 줄. `other`: 펼친 목록의 첫 맨 문장(표시도 추천도 없는 줄).
        /// `cut`: 묶인 카드 안 나누기 버튼.
        case marked, stars, ai, merge, done, others, other, cut
    }

    /// 지금 단계. nil이면 끝났다.
    private(set) var step: Step? = .marked
    /// 화면이 알린 자리(전역 좌표).
    private(set) var frames: [Anchor: CGRect] = [:]
    /// 다른 문장 목록을 펼쳤는지. 맨 문장 단계가 펼침 줄과 펼친 줄 가운데 어디를 비출지 고른다.
    private(set) var othersExpanded = false
    /// 누른 결과를 보이는 동안. 덮개와 안내 카드를 잠깐 걷는다.
    private(set) var isShowingResult = false
    /// 여러 자리를 함께 비출 때 둘레에 둘 여백. 가로는 화면 가장자리에 닿지 않게 좁게 둔다.
    static let wideMarginX = DSSpacing.s1
    static let wideMarginY = DSSpacing.s3
    /// 바탕 없는 줄(펼침 줄)을 비출 때 둘레 여백. 화면 여백(16pt)보다 작게 둔다.
    static let rowMarginX = DSSpacing.s3
    static let rowMarginY = DSSpacing.s1
    /// 카드 위에서 첫 문장 줄 가운데까지(묶음 이름 줄 포함).
    static let firstLineOffset: CGFloat = 44
    /// 나누기 버튼 왼쪽 끝에서 가위 그림까지.
    static let cutIconOffset: CGFloat = 16

    /// 이 코치마크가 붙은 예시 책 세션.
    let sessionId: String
    private let onFinish: () -> Void
    private let showResult: @MainActor () async -> Void

    /// 누른 결과를 보이는 시간.
    static let resultDuration: Duration = .seconds(1)

    /// `showResult`: 결과를 보이는 동안의 기다림. 테스트가 바꿔 넣는다.
    init(
        sessionId: String,
        showResult: @escaping @MainActor () async -> Void = { try? await Task.sleep(for: ReviewCoach.resultDuration) },
        onFinish: @escaping @MainActor () -> Void
    ) {
        self.sessionId = sessionId
        self.showResult = showResult
        self.onFinish = onFinish
    }

    var isActive: Bool { step != nil }

    /// 닫기(✕)를 보일지. 안내 중에는 나가는 길을 두지 않는다. 예시 책을 못 불러왔을 때만 연다.
    func allowsClose(loaded: Bool) -> Bool {
        step == nil || !loaded
    }

    /// 지금 단계가 비출 자리. 화면이 아직 알리지 않았으면 nil(덮개만 보인다).
    var hole: CGRect? {
        guard let step else { return nil }
        // 묶기는 버튼만 비추면 무엇이 묶이는지 안 보인다. 두 문장과 버튼을 함께 비춘다.
        if step == .merge {
            let parts = [frames[.marked], frames[.merge], frames[.ai]].compactMap { $0 }
            guard parts.count == 3 else { return frames[.merge] }
            let union = parts.dropFirst().reduce(parts[0]) { $0.union($1) }
            return union.insetBy(dx: -Self.wideMarginX, dy: -Self.wideMarginY)
        }
        // 펼침 줄은 바탕이 없는 줄이라 그대로 비추면 글자가 테두리에 닿는다. 둘레를 띄운다.
        if anchor(for: step) == .others {
            return frames[.others]?.insetBy(dx: -Self.rowMarginX, dy: -Self.rowMarginY)
        }
        return frames[anchor(for: step)]
    }

    /// 손가락이 누를 자리(전역 좌표). 누를 것의 가운데(표시한 문장 카드만 첫 줄). 별은 다섯 칸이 폭을 나눠 가운데가 셋째 별이다.
    var tapPoint: CGPoint? {
        guard let step else { return nil }
        guard let frame = frames[anchor(for: step)] else { return nil }
        // 표시한 문장 카드는 묶음이면 가운데에 나누기 버튼이 있다. 첫 문장 줄을 가리킨다.
        if step == .marked {
            return CGPoint(x: frame.midX, y: frame.minY + min(Self.firstLineOffset, frame.height / 2))
        }
        // 묶은 카드는 문장 사이에 나누기 버튼이 있다. 손가락 끝이 그 버튼의 가위를 가리켜 "나누기" 글자를 가리지 않는다.
        if step == .split, let cut = frames[.cut] {
            return CGPoint(x: cut.minX + min(Self.cutIconOffset, cut.width / 4), y: cut.midY)
        }
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    /// 안내 카드 본문. 표시 없는 문장 단계는 목록을 펼친 뒤 "펼쳐"를 빼고 누르기만 말한다.
    var message: String? {
        guard let step else { return nil }
        if step == .other, othersExpanded { return String(localized: .coachReviewOtherBodyExpanded) }
        return step.message
    }

    /// 안내 카드 자리. 울림 단계는 별 줄 위의 문장을 가리지 않게 아래에 둔다.
    var tipEdge: DSCoachTipEdge { step == .stars ? .below : .auto }

    /// 단계가 지금 비출 자리. 맨 문장 단계는 펼치기 전엔 펼침 줄, 편 뒤엔 첫 맨 문장.
    private func anchor(for step: Step) -> Anchor {
        if step == .other, othersExpanded { return .other }
        return step.anchor
    }

    func setFrame(_ frame: CGRect, for anchor: Anchor) {
        guard frames[anchor] != frame else { return }
        frames[anchor] = frame
    }

    func removeFrame(for anchor: Anchor) {
        frames[anchor] = nil
    }

    /// 1단계: 표시한 문장 카드를 누름(카드는 그대로 고른 채 둔다).
    func tappedMarked() {
        move(from: .marked)
    }

    /// 화면 상태를 보고 다음 단계로. 되짚어 보기 화면이 상태가 바뀔 때마다 부른다.
    /// `othersExpanded`, `otherSelected`: 다른 문장 목록을 폈는지, 표시도 추천도 없는 문장을 골랐는지.
    func observe(
        markedLevel: Int?, recommendedSelected: Bool, merged: Bool, completing: Bool,
        othersExpanded: Bool = false, otherSelected: Bool = false
    ) {
        self.othersExpanded = othersExpanded
        guard let step else { return }
        switch step {
        case .marked:
            break
        case .stars:
            if markedLevel != nil { move(from: .stars) }
        case .ai:
            if recommendedSelected { move(from: .ai) }
        case .merge:
            if merged { move(from: .merge) }
        case .split:
            if !merged { move(from: .split) }
        case .other:
            if otherSelected { move(from: .other) }
        case .done:
            if completing { finish() }
        }
    }

    private func move(from current: Step) {
        guard step == current, !isShowingResult else { return }
        guard let next = Step(rawValue: current.rawValue + 1) else {
            finish()
            return
        }
        // 표시한 문장 카드는 눌러도 바뀌는 것이 없다. 바로 넘어간다.
        guard current != .marked else {
            DSMotion.perform { step = next }
            return
        }
        // 누른 결과(고른 별, 담긴 문장, 묶인 모습, 나뉜 모습)를 잠깐 보인 뒤 다음 안내로 간다.
        // 그동안 화면은 덮개와 안내 카드를 걷는다.
        DSMotion.perform { isShowingResult = true }
        Task { @MainActor in
            await showResult()
            guard step == current else { return }
            DSMotion.perform {
                isShowingResult = false
                step = next
            }
        }
    }

    private func finish() {
        guard step != nil else { return }
        DSMotion.perform {
            isShowingResult = false
            step = nil
        }
        onFinish()
    }
}
