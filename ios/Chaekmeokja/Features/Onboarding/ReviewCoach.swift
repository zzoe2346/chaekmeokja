import CoreGraphics
import DesignSystem
import Observation

/// 예시 책 되짚어 보기 위 코치마크 6단계(온보딩 Review 보드). 각 단계는 사용자가 직접 해야 넘어간다.
/// 단계는 되짚어 보기 화면 모델의 상태를 보고 넘긴다(`advance(...)`). 언제나 건너뛸 수 있다.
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
        /// 묶인 결과를 목록 전체로 보여 주기. "알겠어요"나 나누기로 넘긴다.
        case overview
        /// 완료 누르기.
        case done

        /// 화면의 단계 수("n / 6").
        var number: Int { rawValue + 1 }

        static let total = allCases.count

        /// 비출 자리의 이름. 화면이 같은 이름으로 자리를 알린다(`ReviewCoach.Anchor`).
        var anchor: Anchor {
            switch self {
            case .marked: .marked
            case .stars: .stars
            case .ai: .ai
            case .merge: .merge
            case .overview: .list
            case .done: .done
            }
        }

        var title: String {
            switch self {
            case .marked: String(localized: .coachReviewMarkedTitle)
            case .stars: String(localized: .coachReviewStarsTitle)
            case .ai: String(localized: .coachReviewAiTitle)
            case .merge: String(localized: .coachReviewMergeTitle)
            case .overview: String(localized: .coachReviewOverviewTitle)
            case .done: String(localized: .coachReviewDoneTitle)
            }
        }

        var message: String {
            switch self {
            case .marked: String(localized: .coachReviewMarkedBody)
            case .stars: String(localized: .coachReviewStarsBody)
            case .ai: String(localized: .coachReviewAiBody)
            case .merge: String(localized: .coachReviewMergeBody)
            case .overview: String(localized: .coachReviewOverviewBody)
            case .done: String(localized: .coachReviewDoneBody)
            }
        }
    }

    enum Anchor: Hashable {
        /// `split`: 묶인 카드의 첫 나누기 캡슐. 전체 보기 단계가 가리키기만 한다.
        case marked, stars, ai, merge, list, done, split
    }

    /// 지금 단계. nil이면 끝났거나 건너뛰었다.
    private(set) var step: Step? = .marked
    /// 화면이 알린 자리(전역 좌표).
    private(set) var frames: [Anchor: CGRect] = [:]

    /// 여러 자리를 함께 비출 때 둘레에 둘 여백. 가로는 화면 가장자리에 닿지 않게 좁게 둔다.
    static let wideMarginX = DSSpacing.s1
    static let wideMarginY = DSSpacing.s3
    /// 카드 위에서 첫 문장 줄 가운데까지(묶음 이름 줄 포함).
    static let firstLineOffset: CGFloat = 44

    /// 이 코치마크가 붙은 예시 책 세션.
    let sessionId: String
    private let onFinish: () -> Void

    init(sessionId: String, onFinish: @escaping () -> Void) {
        self.sessionId = sessionId
        self.onFinish = onFinish
    }

    var isActive: Bool { step != nil }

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
        // 전체 보기는 칸 가장자리의 제목 글자가 테두리에 닿지 않게 둘레를 띄운다.
        if step == .overview {
            return frames[.list]?.insetBy(dx: -Self.wideMarginX, dy: -Self.wideMarginY)
        }
        return frames[step.anchor]
    }

    /// 손가락이 누를 자리(전역 좌표). 누를 것의 가운데(표시한 문장 카드만 첫 줄). 별은 다섯 칸이 폭을 나눠 가운데가 셋째 별이다.
    /// 전체 보기는 누를 것이 없어 nil.
    var tapPoint: CGPoint? {
        guard let step else { return nil }
        // 전체 보기는 누를 것이 없다. 나누기를 가리키기만 한다(`isTapping`).
        if step == .overview {
            return frames[.split].map { CGPoint(x: $0.midX, y: $0.midY) }
        }
        guard let frame = frames[step.anchor] else { return nil }
        // 표시한 문장 카드는 묶음이면 가운데에 나누기 버튼이 있다. 첫 문장 줄을 가리킨다.
        if step == .marked {
            return CGPoint(x: frame.midX, y: frame.minY + min(Self.firstLineOffset, frame.height / 2))
        }
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    /// 손가락이 누르는 움직임을 하는지. 전체 보기는 가리키기만 한다.
    var isTapping: Bool { step != .overview }

    /// 안내 카드 자리. 울림 단계는 별 줄 위의 문장을 가리지 않게 아래에 둔다.
    var tipEdge: DSCoachTipEdge { step == .stars ? .below : .auto }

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
    func observe(
        markedLevel: Int?, recommendedSelected: Bool, merged: Bool, completing: Bool
    ) {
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
        case .overview:
            // 안내대로 나누기를 눌러 다시 나눴으면 다 본 것으로 넘긴다.
            if !merged { move(from: .overview) }
        case .done:
            if completing { finish() }
        }
    }

    /// 5단계: 묶인 결과를 다 봤다("알겠어요").
    func sawOverview() {
        move(from: .overview)
    }

    func skip() {
        finish()
    }

    private func move(from current: Step) {
        guard step == current else { return }
        guard let next = Step(rawValue: current.rawValue + 1) else {
            finish()
            return
        }
        DSMotion.perform { step = next }
    }

    private func finish() {
        guard step != nil else { return }
        DSMotion.perform { step = nil }
        onFinish()
    }
}
