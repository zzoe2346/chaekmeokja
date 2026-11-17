# Report: 내 문장, 문장 상세, 복습 카드 화면

plan: [plan.md](plan.md) · Stack: #199~#208

Stopped: none
Reviewed: 2026-11-17

## Read first
- design: 서명 주소로 그림을 받을 때 인증 미들웨어 없는 세션을 쓴다 (spec Decisions)
- design: 푸시 `highlightId`는 `hl_` 문자열만 받는다 (spec Decisions)
- design: 외 4개는 spec Decisions
- slice: 단위가 9개다. 문장 목록·상세(MY)와 복습 카드·기기 등록(RVW)은 서로 기다리지 않아 폴더를 둘로 나눴어야 했다

## Assumptions
- my-sentences-list: 화면 제목은 "내 문장", 탭 이름은 ①의 "문장" 그대로
- my-sentences-list: 새로 고침·다시 해 보기가 실패하면 보이던 목록을 비우고 불러오지 못함을 보인다. spec은 첫 쪽 실패만 정했다
- slice: 패키지 API(V57, V58)는 상세 단위에서 한꺼번에 더한다. V57이 ID 하나로 모든 함수를 보기 때문이다
- slice: 캔버스 보드(버전 1794114384-b0db)는 /slice에서 다시 읽지 않았다. spec이 문구와 모양을 적어 두었고 /build가 화면을 만들 때 읽는다

- my-sentences-filter-search: 검색 칸 글자는 바로 바꾸고 0.3초 기다림만 따로 돈다. 새 입력이 오면 앞 기다림과 앞 요청을 그때 바로 취소한다
- my-sentences-filter-search: `MySentencesView(bookId:)`로 연 칩은 책 목록에 그 책이 있어야 제목이 보인다. 목록을 못 받으면 "모든 책"으로 보인다
- my-sentences-filter-search: 검색이 422면 빈 결과 문구를 숨기고 서버 `message`만 보인다
- highlight-detail: 연관 있는 문장의 `bookTitle`이 null이면 출처를 "지운 책"으로 보인다. spec에 문구가 없다
- highlight-detail: 문장 탭(`MySentencesView()`)은 제 `NavigationStack`을 갖고, 한 책으로 연 `MySentencesView(bookId:)`는 부른 쪽 스택의 `\.openHighlight`와 S13 목적지를 쓴다. 서재 스택이 둘 다 넣는다
- highlight-photo: 작은 그림은 상세를 열 때 원본을 받아 줄인다(ios/CLAUDE.md D11). "원본"은 같은 받은 그림을 크게 연다
- highlight-photo: 앱의 `PhotoImageLoader`는 실제 시계로 만료를 본다. 두 손가락 확대만 만들었다(더블 탭·이동은 spec에 없음)
- highlight-edit: `highlightEditMaxLength`가 없는 옛 설정 캐시면 앱은 길이를 막지 않고 서버 422 `message`를 보인다
- highlight-edit: 바뀐 문장은 `AppModel.publish`가 번호 붙은 `lastHighlightChange`로 내보내고 문장 탭·서재 뷰가 `onChange`로 받는다
- highlight-ai-fix: 429·503·연결 실패 밖의 ai-correction 오류는 "AI로 고치지 못했어요. 잠시 뒤에 다시 해 주세요". spec에 문구가 없다
- highlight-ai-fix: 로딩 중 시트를 닫았다 다시 열면 새로 부르지 않고 도는 결과를 보인다
- highlight-page-delete: 쪽수에 숫자가 아닌 글을 넣으면 보내지 않고 "쪽수는 숫자로 적어 주세요". 쪽수 저장 연결 실패는 "인터넷에 연결되어 있지 않아요", 그 밖은 "저장하지 못했어요. 다시 해 주세요". spec에 문구가 없다
- highlight-page-delete: 더 보기 메뉴는 상세 오른쪽 위 `ellipsis.circle`
- review-card: `.launching`·`.agreement`·`.launchFailed`에서 누른 푸시는 미뤄 두고, `.signIn`·`.updateRequired`에서 누른 푸시는 버린다
- review-card: 카드 문장 글자 모양은 `SentenceLength` 단계(상세와 같음). 출처의 책이 지워졌으면 "지운 책"
- device-register: `.main` 전에 받은 토큰은 들고 있다가 `.main`이 되면 보낸다. 보낸 토큰은 두지 않아, 다시 `.main`이 되어 시스템이 준 토큰은 또 보낸다
- device-register: `PushRegistrar`는 `AppModel`이 상태가 바뀔 때 넣는 `isMain`으로 `.main`을 안다
- highlight-detail: 상세 날짜 줄은 상대 날짜가 아니라 "10월 24일에 먹음"(해가 다르면 연도)이다. 사용자 기기 시간대로 센다

## Changes
- rebase: main을 따라잡을 때 맨 위 층 회고 커밋의 `docs/dev/lessons.md` 덧붙인 줄이 main이 같은 자리에 더한 줄과 부딪혀, 두 쪽 줄을 모두 남겼다(뜻이 바뀌지 않는 덧붙임 표)
- highlight-detail: 패키지 API를 plan Shape의 `HighlightsAPI` 하나가 아니라 `HighlightDetailAPI`(detail, similar)·`HighlightEditAPI`(edit, aiCorrection, delete)·`PhotosAPI`·`DevicesAPI`로 나눴다. 뒤 단위가 메서드를 더해도 앞 단위의 테스트 가짜가 깨지지 않게
- highlight-detail: `JsonNode` 본문(`PATCH`)과 `anyOf` 응답을 위해 `RawJSONSend.swift`(`sendJSON`, `sendNoContent`)와 `RawJSON.pathSegment`를 더했다
- highlight-detail: 연관 문장 id 클로저 인자 타입이 `Int?`로 추론되던 준비 고침 커밋(`(number: Int) in`, 판정 줄 그대로)
- highlight-photo: V21 테스트의 서명 주소 만료를 고정 시계가 아닌 실제 시계 기준으로 준비하는 준비 고침 커밋(판정 줄 그대로)
- my-sentences-list: plan의 "`BooksAPI.books`의 `status`를 선택으로"를 따로 둔 `AllBooksAPI.allBooks(cursor:)`로 바꿨다. 있던 테스트 가짜(`BookListFakes`)가 `status` 필수 시그니처에 맞춰져 있다
- my-sentences-list: 패키지 `HighlightsAPI.list`는 `RawJSON.getJSON`으로 읽는다. 생성 코드가 `HighlightItem.book`(`anyOf: [$ref, null]`)을 뺀다. 쿼리 퍼센트 인코딩 도우미 `RawJSON.path`를 더했다
- my-sentences-list: 테스트 가짜의 `forEach`를 `for`로 바꾸는 포맷 준비 고침 커밋(판정 줄 그대로)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 뷰 `.task`가 취소되면(탭 전환, 줄이 화면 밖, 새로 고침 취소) 취소를 실패로 보여 오류 화면·"더 불러오지 못했어요"·개수 없는 머리 줄이 남는다 | Medium | fixed | 요청을 화면 모델이 가진 Task로 돌려 화면 취소와 떼었다 | my-sentences-list |
| 새로 고침이 실패하면 보이던 목록이 오류 화면으로 바뀐다 | Medium | kept | spec이 정하지 않았고 다시 해 보기로 돌아온다(Assumptions) | my-sentences-list |
| 책을 고른 뒤 늦게 온 책 목록이 개수를 바꿀 수 있다 | Medium | kept | 책 목록은 한 번만 받고 개수는 고른 `bookId`로 그때 센다. 단위 2에서 다시 본다 | my-sentences-list |
| 다음 쪽 `id`가 앞 쪽과 겹치면 줄이 중복된다 | Low | kept | 커서 방식이라 드물다 | my-sentences-list |
| 응답 항목 하나가 디코드에 실패하면 쪽 전체가 실패한다 | Low | kept | 계약 밖 응답이다 | my-sentences-list |
| 책·검색어를 바꾸는 중 앞 조건의 다음 쪽 요청이 돌면 새 목록의 다음 쪽이 막힌다 | Medium | fixed | 첫 쪽을 새로 부를 때 다음 쪽 잠금을 풀고 옛 응답은 번호로 버린다 | my-sentences-filter-search |
| 새 입력이 와도 앞 요청은 0.3초 뒤에야 취소된다(spec "새 입력이 오면 앞 요청을 취소") | Medium | fixed | 입력 때 앞 요청을 바로 취소하고 번호를 올린다 | my-sentences-filter-search |
| 기다림이 끝나는 순간 새 글자가 오면 옛 검색어로 한 번 더 부른다 | Medium | fixed | 기다림 뒤 취소를 다시 본다 | my-sentences-filter-search |
| 취소이고 번호가 같으면 `.loading`에 머물 수 있다 | Medium | kept | 취소는 새 불러오기에서만 오고 그때 번호가 오른다 | my-sentences-filter-search |
| 다음 쪽 요청이 404(고른 책이 지워짐)면 "더 불러오지 못했어요"만 보인다 | Medium | kept | spec은 첫 쪽 404만 정했다. 당겨서 새로 고침하면 모든 책으로 돌아간다 | my-sentences-filter-search |
| 422면 빈 결과 문구와 서버 `message`가 같이 보인다 | Low | fixed | 검색 에러가 있으면 빈 상태를 숨긴다 | my-sentences-filter-search |
| 검색 칸 바인딩이 비동기로 글자를 바꿔 한글 조합이 되돌려질 수 있다 | Low | fixed | 글자는 바로 바꾸고 기다림만 Task로 | my-sentences-filter-search |
| 칩이 책 목록이 없으면 "모든 책"으로 보인다 | Low | kept | 거르기는 맞게 된다(Assumptions) | my-sentences-filter-search |
| 공백만 다른 입력·책 고르기와 입력 대기가 겹치면 같은 요청이 한 번 더 간다 | Low | kept | 최종 상태는 같고 요청만 는다 | my-sentences-filter-search |
| 한 책으로 연 S12에서 부른 쪽이 `\.openHighlight`를 안 넣으면 줄을 눌러도 무반응 | Medium | kept | 지금 부르는 쪽(⑤ S15)은 서재 스택 안이라 서재가 넣는다. spec "다른 폴더가 쓰는 것"과 같다 | highlight-detail |
| 줄 누르기→S13 뷰 연결은 모델 `path`만 테스트한다 | Medium | kept | 뷰 탐색 테스트 도구가 없다(lessons의 iOS 컴포넌트 줄과 같은 종류). Not tested와 사람 확인 | highlight-detail |
| 서재 스택 안의 `MySentencesView(bookId:)`가 S13 목적지를 두 번 등록한다 | Low | fixed | 목적지는 스택을 가진 쪽만 등록한다 | highlight-detail |
| 상세 `load`에 중복 방지가 없다 | Low | kept | 다시 해 보기 버튼이 로딩 중 사라진다 | highlight-detail |
| `similar` 실패(401 포함)를 빈 목록으로 삼킨다 | Low | kept | spec "similar만 실패하면 연관 영역을 숨긴다" | highlight-detail |
| `pathSegment`가 `..` id를 그대로 붙인다 | Low | kept | 이 층의 id는 서버 응답에서만 온다. 푸시 id는 `hl_` 검사(V46)가 막는다 | highlight-detail |
| 상세 화면이 사진 로더를 받지 않아 사진이 안 보임 | High | fixed | 뷰가 `appModel.photoLoader`를 넘긴다. 로더가 없으면 실패 문구 | highlight-photo |
| 다른 사용자로 로그인할 때 사진 캐시가 남음 | Medium | fixed | 사용자 id가 바뀌면 서재 캐시와 함께 비운다 | highlight-photo |
| 상세를 열면 원본을 바로 받는다 | Medium | kept | 썸네일을 앱이 원본에서 만든다(D11) | highlight-photo |
| 로그아웃 뒤 열린 화면 모델에 그림이 남음 | Medium | kept | 로그아웃이 탭 화면을 내려 모델이 사라진다 | highlight-photo |
| 비운 뒤 끝난 받기를 기다리던 옛 화면이 그림을 받음 | Low | kept | 캐시에는 넣지 않는다(번호 검사) | highlight-photo |
| 검색·책으로 거른 목록에서 고친 글이 조건을 벗어나도 줄이 남음 | Low | kept | 그 줄만 고치고 다시 부르지 않는다(V37). 새로 고침에서 맞춰진다 | highlight-edit |
| 바뀜 뒤 서재 `load()`가 진행 중 불러오기와 겹침 | Low | kept | 다음 불러오기에서 맞춰진다 | highlight-edit |
| 시간 초과인데 서버에 반영된 고치기를 다시 저장 | Low | kept | 같은 글이라 결과가 같다 | highlight-edit |
| 로딩 중 시트를 닫고 다시 누르면 ai-correction이 두 번(하루 횟수 두 번) | Medium | fixed | 요청이 끝날 때까지 새 호출을 막고 다시 연 시트가 그 결과를 받는다 | highlight-ai-fix |
| 적용 PATCH 중 시트를 닫으면 저장되거나 실패가 사라짐 | Medium | fixed | 적용 중에는 닫기와 취소를 막는다 | highlight-ai-fix |
| TextDiff가 O(n·m) 표를 메인 액터에서 만든다 | Low | kept | 글은 `highlightEditMaxLength`(2000자) 안이다 | highlight-ai-fix |
| 쪽수는 사진 단위인데 `.edited`는 이 문장에만 나가 같은 사진의 다른 문장이 옛 쪽수로 남음 | Medium | kept | 다른 문장 id를 모른다. 새로 고침에서 맞춰진다 | highlight-page-delete |
| 복습 카드 안 S13에서 카드 문장을 지우면 카드 루트가 남음 | Low | kept | 카드를 닫으면 사라지고 다시 열면 404 문구 | highlight-page-delete |
| 이미 `.signIn`일 때 누른 앞 계정 푸시가 다음 로그인에서 열림 | Medium | fixed | `.signIn`·`.updateRequired`면 미뤄 두지 않는다 | review-card |
| 꺼진 앱을 푸시로 열면 탭이 버려짐 | Medium | fixed | AppDelegate가 들고 있다가 `appModel`을 넣을 때 넘긴다 | review-card |
| 카드를 바꿀 때 바인딩 setter nil이 새 카드를 닫을 수 있음 | Low | kept | 실기기 확인(Not tested) | review-card |
| 카드를 바꾸거나 로그아웃할 때 진행 중 `load()`를 취소하지 않음 | Low | kept | 버려진 카드 인스턴스에만 쓴다 | review-card |
| 로그아웃 뒤 기기 해제가 없어 앞 계정 복습 푸시가 이 기기로 올 수 있음 | Medium | kept | 기기 해제는 ⑤(SET-04)의 몫(spec 기기 등록 절) | device-register |
| PUT 실패 한 번이면 그 토큰은 이번 실행에서 다시 안 보냄(계정이 바뀌어도) | Medium | kept | spec "이번 실행에서는 다시 보내지 않는다"(V54). 다음 실행·다음 토큰에 보낸다 | device-register |
| `.main` 전 받은 토큰을 로그아웃에 지우지 않음 | Low | kept | 기기 토큰이라 계정 값이 아니다 | device-register |

## Not tested
- my-sentences-list: 취소된 호출(탭 전환, 줄 사라짐, 새로 고침 취소), 책 목록 `nextCursor` 이어 받기(V4, 단위 2), `retryMore`가 다시 실패하는 경우
- my-sentences-list: 뷰 연결(문장 탭의 `MySentencesView`, 줄 `.task`의 `rowDidAppear`, 4줄 자르기, 다시 해 보기 버튼)
- my-sentences-filter-search: 뷰 연결(검색 칸, 칩→시트, `MySentencesView(bookId:)`→모델, 422 문구 위치), 책과 검색어를 함께 고른 다음 쪽(`q`·`cursor`), 404 뒤 지워진 책이 시트에 남는 것
- highlight-detail: SwiftUI 뷰 연결(줄 누르기 push, `\.openHighlight`, 해보기 줄 `Button`), 날짜 줄의 자정 경계·다른 시간대, `/`·`?`가 든 id의 경로 인코딩, `sendNoContent`가 204 아닌 2xx도 성공으로 치는 것
- highlight-photo: 뷰 연결(작은 그림, 사진 보기, 확대 제스처, 닫기), 기본 `makeConfiguration()` 설정, 새 화면 모델 사이의 로더 캐시 재사용, 받는 중 `clear()`
- highlight-edit: `publish`→`onChange` 뷰 연결, 같은 바뀜 연속, 뷰가 `editMaxLength`를 넘기는 것, 시트 버튼·안내 문구
- highlight-ai-fix: 뷰(시트, 취소선·강조, 닫기 막기), 로딩 중 닫고 다시 누르기, 적용 중 닫기, 적용 422, TextDiff 이모지·긴 글
- highlight-page-delete: 알림·메뉴 뷰 연결, `dismiss()`로 닫힘, 숫자 아닌 쪽수, 쪽수 저장 연결 실패 문구
- review-card: AppDelegate `didReceive`·`willPresent` 실제 호출, 꺼진 앱 푸시, fullScreenCover 바인딩(밀어 닫기, 카드 바꾸기), 카드 뷰, 서재 카드 누르기, `.signIn`에서 누른 푸시
- device-register: V59가 클래스 설명만 봐 속에 든 토큰을 못 잡음, `ChaekmeokjaApp`의 `appVersion` 연결, `.ephemeral` 권한, 시스템 권한·등록 자리와 AppDelegate 콜백, `aps-environment`가 빌드에 들어간 것, 로그아웃과 PUT이 겹치는 경우
