#if DEBUG
    /// 같은 화면을 다른 가짜 데이터로 여는 상태. 실행 인자 `-screen review -state lowOcr`.
    ///
    /// `-state`가 없으면 `standard`(지금까지의 `-screen`과 같은 화면). 화면마다 쓸 수 있는 상태는 `ScreenCatalog`가 묶는다.
    /// 새 상태: 여기에 case 하나, `ScreenCatalog.entries`에 줄 하나, `ScreenLaunch`에서 가짜를 고르는 곳 하나.
    enum ScreenState: String, CaseIterable, Sendable {
        /// 기본(지금까지의 `-screen`). 되짚어 보기는 다 읽음, 서재는 책 있음.
        case standard

        // 되짚어 보기
        /// 하나는 다 읽음, 하나는 읽는 중.
        case mixedDigesting
        /// 첫 장은 못 읽음(`low_ocr`), 둘째 장은 다 읽음.
        case lowOcr
        /// 서버에 한 장(다 읽음), 기기에서 올리는 중 두 장.
        case uploading
        /// 사진 둘 다 읽는 중.
        case allDigesting
        /// 사진 둘 다 AI 추천을 받기 전. "AI 추천 받기"를 누르면 약 2초 뒤 추천 둘이 온다.
        case recommendButton
        /// `recommendButton`과 같고, 화면이 열린 3초 뒤 첫 사진을 스스로 누른 것처럼 한다(녹화용).
        case recommendButtonAuto
        /// 찍을 때 1번째 사진에서 추천 문장(6번)만 골라 둠. 그 사진은 미리 골라져 있고 사진 줄에 체크,
        /// 아래에 "사진 2장 중 찍을 때 고른 사진 1장".
        case capturePicked
        /// 표시한 문장이 없는 사진. 되짚어 보기는 첫 사진, 촬영은 고르기 시트가 그 페이지의 전체 문장을 펼친 채로 보인다.
        case noMarks

        // 찍은 직후 고르기(촬영)
        /// 확인 카드에 "이 쪽 문장 고르기" 줄.
        case pickRow
        /// 고르기 시트, 표시한 문장을 찾는 중.
        case pickFinding
        /// 고르기 시트, 표시한 문장 카드를 고른다.
        case pickChoosing
        /// 고르기 시트, 글자를 잘 읽지 못함.
        case pickUnreadable

        // 서재
        /// 책이 없는 서재.
        case empty
        /// 서재를 불러오지 못함(오프라인, 캐시 없음). 책 고르기는 읽는 책 목록 실패, 시작 실패는 500.
        case failed
        /// 이어서 하기 3개(하나는 마치기만 남음)라 목록 끝 "1개 더 보기" 줄, 다 읽은 책 4권.
        case morePending

        // 책 상세
        /// 다 읽은 책. 머리 칩 "다 읽음", 기록 5개라 목록 끝 "기록 2개 더 보기" 줄.
        case finishedBook

        // 화면 안 오류와 404
        /// 책 상세·문장 상세가 404, 버튼 없음.
        case notFound
        /// 지우기가 500. 책·문장 상세는 지우면 내용 맨 위 한 줄, 계정 지우기는 버튼 위 한 줄.
        case deleteFailed
        /// 책 상세에서 책은 받았고 문장 목록만 실패. 문장 칸 자리에 "문장을 불러오지 못했어요".
        case highlightsFailed
        /// 독서 중 "이 독서 취소"가 500. 아래 막대 위 한 줄.
        case cancelFailed

        // 세션 화면
        /// 불러오는 중에 머묾. 독서 중은 세션 조회가 끝나지 않아 표지 자리와 시계 "--:--",
        /// 찍기는 카메라 권한 확인이 끝나지 않아 닫기와 꺼진 셔터.
        case sessionLoading
        /// 독서 중인 책에 표지 그림이 있음(책 검색으로 넣은 책). 그림은 받지 않고 미리 넣어 둔 가짜 그림.
        case coverPicture
        /// 남긴 문장 0개인 독서 끝. 제목 "이번 독서를 마쳤어요" 한 줄, "방금 남긴 문장" 칸 없음.
        case noSentences

        // 알림창과 안내
        /// 독서 중 사진 한도 알림창(업로드 큐가 409 `PHOTO_LIMIT_REACHED`를 받음).
        case photoLimit
        /// 책 추가에서 같은 책 안내(409 `BOOK_DUPLICATE`).
        case duplicate

        // 처리 중
        /// 목록 끝에서 다음 쪽을 받는 중. 끝 줄 자리에 작은 돌림표(문장 탭, 책 고르기).
        case loadingMore
        /// 책 고르기에서 책을 눌러 독서를 시작하는 중. 그 줄 오른쪽 돌림표, 목록 꺼짐.
        case starting
        /// 책 거르기에서 찾는 책이 없음. "찾는 책이 없어요" 한 줄.
        case searchEmpty
        /// 계정 지우는 중. "계속" 버튼 안 돌림표, 화면 꺼짐.
        case deleting
        /// 책 추가에서 책을 넣는 중. "추가하고 독서 시작" 글자 옆 돌림표.
        case adding

        // 오늘의 문장과 문장 상세
        /// 오늘의 문장에 남긴 울림과 한 줄 감상(문장 상세의 감상 칸에 보임).
        case withFeeling
        /// 사진 있는 문장(132쪽)의 문장 고치기 시트가 열림. 쪽수 줄과 안내 두 줄.
        case editing

        // 독서 마침 흐름. 개발 도구가 시제품과 나란히 연다.
        /// 독서 끝 결산 장 4장: 문장 5개(울림 3, 5, 없음, 4, 5)라 인생문장이 금색.
        case wrap
        /// 독서 중부터 결산까지 가짜 서버로 이어 간다. 독서 끝 → 되짚어 보기 → 마치기 → 결산(한 장).
        case fullFlow

        // 결산 공유(독서 끝 결산의 "공유하기"). 결산 장 가짜로 결산을 열고 공유 시트를 띄운다.
        /// 공유 시트만 연다(첫 시안, 문장 5개).
        case share
        /// 그 시안을 고르고 영상까지 만든다(iOS 공유 시트는 띄우지 않음). 시안 영상 찍기에 쓴다.
        case shareS1
        case shareS2
        case shareS3
        case shareS4
        case shareS5
        case shareS6

        // 스캔(바로 찍기)
        /// 넣을 곳 띠에서 둘째 책을 고름. 위 띠 제목이 "<책 제목>에 넣기".
        case scanBook
        /// 넣을 곳 띠의 [다른 책]을 눌러 책 고르기 시트가 뜸.
        case scanOther

        // 첫 진입(로그인 L2, 약관 T1).
        /// 로그인부터 첫 서재까지 가짜 서버로 이어 간다. 로그인(Apple·개발용 모두 가짜) → 약관 시트 → 빈 서재.
        case firstEntry
        /// 되짚어 보기 코치마크 5단계를 띄운다(온보딩 예시 책과 같은 안내).
        case coach
        /// 설정 계정 칸이 게스트("게스트로 쓰는 중", Apple로 보관하기).
        case guest

        /// 결산 공유 상태의 시안. 다른 상태는 nil.
        var shareStyle: FinishShareStyle? {
            switch self {
            case .share, .shareS1: .s1
            case .shareS2: .s2
            case .shareS3: .s3
            case .shareS4: .s4
            case .shareS5: .s5
            case .shareS6: .s6
            default: nil
            }
        }

        /// 공유 시트를 연 뒤 영상까지 만드는지.
        var makesShare: Bool { shareStyle != nil && self != .share }

        /// 결산 장 가짜(문장 5개와 울림)로 여는 상태.
        var usesWrapFixtures: Bool { self == .wrap || self == .fullFlow || shareStyle != nil }

        /// 실행 인자에서 `-state <case>`를 읽는다. 없거나 모르는 이름이면 `standard`.
        init(arguments: [String]) {
            guard let index = arguments.firstIndex(of: "-state"), index + 1 < arguments.count,
                let state = ScreenState(rawValue: arguments[index + 1])
            else {
                self = .standard
                return
            }
            self = state
        }
    }
#endif
