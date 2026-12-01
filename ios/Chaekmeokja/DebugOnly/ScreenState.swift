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

        // 서재
        /// 책이 없는 서재.
        case empty
        /// 서재를 불러오지 못함(오프라인, 캐시 없음).
        case failed
        /// 이어서 하기 3개(하나는 마치기만 남음)라 목록 끝 "1개 더 보기" 줄, 다 읽은 책 4권(SEO-228).
        case morePending

        // 책 상세
        /// 다 읽은 책. 머리 칩 "다 읽음", 기록 5개라 목록 끝 "기록 2개 더 보기" 줄(SEO-228).
        case finishedBook

        // 알림창과 안내
        /// 독서 중 사진 한도 알림창(업로드 큐가 409 `PHOTO_LIMIT_REACHED`를 받음).
        case photoLimit
        /// 책 추가에서 같은 책 안내(409 `BOOK_DUPLICATE`).
        case duplicate
        /// 해보기 탭에서 해보기를 지운 뒤 "실행 취소" 띠.
        case deletedToast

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
