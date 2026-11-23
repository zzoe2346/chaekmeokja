#if DEBUG
    /// 앱 화면 목록의 기준. Debug 빌드에서 실행 인자 `-screen <case>`로 그 화면을 가짜 데이터로 바로 연다.
    ///
    /// 화면 ID(S01~S19) 대신 case 이름 하나로 부른다. 새 화면을 만들면 여기에 case를 더하고 `ScreenLaunch`에서 연다.
    /// Release 빌드에는 들어가지 않는다(이 파일은 `#if DEBUG`, 가짜는 Release 설정의 `EXCLUDED_SOURCE_FILE_NAMES`).
    enum Screen: String, CaseIterable, Sendable {
        /// 컴포넌트 보기(`ComponentGallery`)
        case gallery
        /// 로그인(S01)
        case signIn
        /// 약관 확인(AUTH-04)
        case agreement
        /// 업데이트 필요(S19)
        case updateRequired
        /// 시작 실패
        case launchFailed
        /// 서재 탭(S03)
        case library
        /// 문장 탭(S12)
        case highlights
        /// 해보기 탭(S14)
        case actions
        /// 책 상세(S15)
        case book
        /// 문장 상세(S13)
        case highlight
        /// 해보기 상세(S18)
        case action
        /// 설정(S17)
        case settings
        /// 계정 삭제 사유(SET-05)
        case accountDelete
        /// 복습 카드(S16)
        case reviewCard
        /// 해보기 제안(S10)
        case actionSuggest
        /// 독서 완료 요약(S11)
        case summary

        /// 실행 인자에서 `-screen <case>`를 읽는다. 없거나 모르는 이름이면 nil.
        init?(arguments: [String]) {
            guard let index = arguments.firstIndex(of: "-screen"), index + 1 < arguments.count else { return nil }
            self.init(rawValue: arguments[index + 1])
        }
    }
#endif
