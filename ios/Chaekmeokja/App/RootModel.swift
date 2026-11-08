import Observation

/// 루트 화면의 화면 모델. 화면 모델 모양(ADR 0029)을 처음 보이는 자리다.
@MainActor
@Observable
final class RootModel {
    let title = "책먹자"
}
