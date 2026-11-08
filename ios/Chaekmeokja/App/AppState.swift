/// 앱 루트가 보여 줄 화면.
enum AppState: Equatable {
    /// 시작 분기를 도는 중.
    case launching
    /// 앱 버전이 최소 지원 버전보다 낮다(S19).
    case updateRequired
    /// 설정이나 내 정보를 받지 못했고 기기에 둔 값으로도 진행할 수 없다.
    case launchFailed
    /// 로그인(S01).
    case signIn
    /// 나이 확인과 약관(`v2-Agreement`).
    case agreement
    /// 탭 3개.
    case main
}
