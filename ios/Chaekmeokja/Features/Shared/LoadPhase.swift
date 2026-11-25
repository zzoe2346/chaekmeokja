/// 한 번 받아 그리는 화면의 상태. 화면 모델은 `typealias Phase = LoadPhase`로 쓴다.
enum LoadPhase: Equatable {
    case loading
    case loaded
    /// 404. 지웠거나 없는 것이다.
    case notFound
    case failed
}
