import Observation

@testable import Chaekmeokja

/// 예시 책 되짚어 보기 코치마크 테스트가 쓰는 가짜와 도우미.

/// `ReviewCoach`의 `showResult`(결과를 보이는 동안의 기다림) 가짜.
///
/// 앱은 1초 자지만, 이 가짜는 `open()`을 부를 때까지 붙잡는다. 기다림이 시작됐다는 것은 `arrival()`로 안다.
@MainActor
final class CoachResultGate {
    /// `show()`가 불린 수(결과를 보인 횟수).
    private(set) var shownCount = 0
    private var held: [CheckedContinuation<Void, Never>] = []
    private var arrivals: [CheckedContinuation<Void, Never>] = []

    /// 코치마크가 부른다. `open()`까지 돌아오지 않는다.
    func show() async {
        shownCount += 1
        await withCheckedContinuation { continuation in
            held.append(continuation)
            let waiting = arrivals
            arrivals = []
            for arrival in waiting {
                arrival.resume()
            }
        }
    }

    /// 붙잡힌 기다림이 생길 때까지 기다린다. 이미 있으면 바로 돌아온다.
    func arrival() async {
        guard held.isEmpty else { return }
        await withCheckedContinuation { arrivals.append($0) }
    }

    /// 붙잡힌 기다림 하나를 끝낸다(1초가 지난 것).
    func open() {
        guard !held.isEmpty else { return }
        held.removeFirst().resume()
    }
}

/// `onFinish`가 불린 수.
@MainActor
final class CoachFinishCounter {
    var count = 0
}

/// 가짜 기다림을 넣은 코치마크 하나.
@MainActor
struct CoachHarness {
    let coach: ReviewCoach
    let gate: CoachResultGate
    let finishes: CoachFinishCounter

    init() {
        let gate = CoachResultGate()
        let finishes = CoachFinishCounter()
        self.gate = gate
        self.finishes = finishes
        coach = ReviewCoach(
            sessionId: "ss_sample",
            showResult: { await gate.show() },
            onFinish: { finishes.count += 1 }
        )
    }

    /// 결과 보기가 시작되길 기다렸다가 끝내고, 코치마크가 결과 보기를 걷을 때까지 기다린다.
    func passResult() async {
        await gate.arrival()
        gate.open()
        await CoachWaiting.until { !coach.isShowingResult }
    }

    /// 그 상태를 알리고 결과 보기를 지난다. 단계가 넘어가는 상태일 때만 쓴다(아니면 끝나지 않는다).
    func observe(
        markedLevel: Int?, recommendedSelected: Bool, merged: Bool, othersExpanded: Bool = false,
        otherSelected: Bool = false
    ) async {
        coach.observe(
            markedLevel: markedLevel, recommendedSelected: recommendedSelected, merged: merged, completing: false,
            othersExpanded: othersExpanded, otherSelected: otherSelected)
        await passResult()
    }

    /// 표시한 문장을 누르고 별을 매겨 AI 추천 단계까지.
    func walkToAi() async {
        coach.tappedMarked()
        await observe(markedLevel: 4, recommendedSelected: false, merged: false)
    }

    /// AI 추천을 담아 묶기 단계까지.
    func walkToMerge() async {
        await walkToAi()
        await observe(markedLevel: 4, recommendedSelected: true, merged: false)
    }

    /// 묶어서 나누기 단계까지.
    func walkToSplit() async {
        await walkToMerge()
        await observe(markedLevel: 4, recommendedSelected: true, merged: true)
    }

    /// 다시 나눠 표시 안 한 문장 단계까지.
    func walkToOther() async {
        await walkToSplit()
        await observe(markedLevel: 4, recommendedSelected: true, merged: false)
    }

    /// 표시 안 한 문장을 골라 마치기 단계까지.
    func walkToDone() async {
        await walkToOther()
        await observe(
            markedLevel: 4, recommendedSelected: true, merged: false, othersExpanded: true, otherSelected: true)
    }

    /// 마치기 단계에서 마친다. 마치기 단계가 결과를 보이든 바로 끝나든 안내가 끝날 때까지 간다.
    func complete() async {
        coach.observe(
            markedLevel: 4, recommendedSelected: true, merged: false, completing: true, othersExpanded: true,
            otherSelected: true)
        guard coach.step != nil else { return }
        await gate.arrival()
        gate.open()
        await CoachWaiting.until { coach.step == nil }
    }
}

@MainActor
enum CoachWaiting {
    /// `condition`이 참이 될 때까지 기다린다. 시간을 재지 않고, `condition`이 읽은 값이 바뀔 때마다 다시 본다.
    /// 참이 되지 않으면 끝나지 않으니 부르는 테스트에 `.timeLimit`을 둔다.
    static func until(_ condition: () -> Bool) async {
        while !condition() {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                withObservationTracking {
                    _ = condition()
                } onChange: {
                    continuation.resume()
                }
            }
        }
    }
}
