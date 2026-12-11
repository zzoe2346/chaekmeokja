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
        /// 홈 탭(S03). 읽고 있는 책 히어로와 오늘 할 것. 옛 서재 화면을 이어 받아 이름은 그대로 둔다.
        case library
        /// 서재 탭. 표지 책장(`ShelfView`)
        case shelf
        /// 문장 탭(S12)
        case highlights
        /// 기록 탭. 이번 달 기록, 지난달은 빈 달
        case stats
        /// 책 상세(S15)
        case book
        /// 문장 상세(S13)
        case highlight
        /// 설정(S17)
        case settings
        /// 계정 삭제 사유(SET-05)
        case accountDelete
        /// 복습 카드(S16)
        case reviewCard
        /// 독서 완료 요약(S11)
        case summary
        /// 독서 중
        case reading
        /// 촬영
        case capture
        /// 되짚어 보기
        case review
        /// 책 추가 시트
        case bookAdd
        /// 책 고르기 시트
        case bookPicker
        /// 가이드 시트
        case guide
        /// 서랍 시트(책을 정하지 않고 찍어 둔 묶음). 뒤에 홈의 쌓인 종이
        case drawer
        /// 책 거르기 시트
        case bookFilter
        /// 스캔(바로 찍기). 셔터 위 넣을 곳 띠, 기본은 서랍
        case scan
        /// 오픈소스 라이선스
        case openSourceLicenses
        /// 시작 중
        case launching
        /// 온보딩 소개 영상(영상 파일이 없으면 6초 자리 화면)
        case introVideo

        /// 실행 인자에서 `-screen <case>`를 읽는다. 없거나 모르는 이름이면 nil.
        init?(arguments: [String]) {
            guard let index = arguments.firstIndex(of: "-screen"), index + 1 < arguments.count else { return nil }
            self.init(rawValue: arguments[index + 1])
        }
    }
#endif
