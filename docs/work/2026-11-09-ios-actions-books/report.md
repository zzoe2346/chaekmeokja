# Report: 해보기 목록·상세와 책 상세 화면

plan: [plan.md](plan.md) · Stack: #210~#216

Stopped: none
Reviewed: 2026-11-17

## Read first
- design: 지운 책의 사진이 ②의 업로드 큐에 남아도 이 폴더는 건드리지 않고, 올리기 404면 ②가 버린다고 봄 (spec Decisions, 위험: 데이터정합)
- design: 두 번 누르기는 요청 중 버튼을 끄고, 줄 체크는 그 줄만 막음 (spec Decisions, 위험: 중복)
- design: 로그와 오류 설명에 해보기 문구·문장 본문을 넣지 않음 (spec Decisions, 위험: 데이터노출)
- 3: S18에서 지운 뒤 "실행 취소" 띠는 해보기 탭 목록에서 연 경우에만 뜸. 서재·문장 탭·복습 카드·책 상세에서 연 S18은 지우면 상세만 닫힘 (spec "그 화면에 같은 띠", 띠는 목록 화면에만 있음)

## Assumptions
- 5: 상태 바꾸기·지우기의 연결 실패는 머리 아래 "바꾸지 못했어요. 다시 해 주세요" / "지우지 못했어요. 다시 해 주세요" (spec에 규칙 없음, S18과 같음)
- 5: 지우기 404도 `onBookChanged`를 불러 서재가 다시 부름 (책이 이미 없음)
- 5: S15는 서재 스택에서만 `onBookChanged`를 이음. 다른 스택에서 연 S15는 지우면 그 S15부터 닫기만 함
- slice: 탭 스택 경로를 `HighlightRoute`에서 `AppRoute`(`.book`, `.action`, `.highlight`)로 바꾸고, 문장 탭과 복습 카드의 S13 해보기 줄도 `.action`으로 붙임 (spec 경로 표에 문장 탭이 없지만 MY-07은 S13의 해보기를 누르면 S18)
- slice: V33은 해보기 탭 스택(S18 → S13 → 해보기 줄)에서 확인함 (S13이 처음 같은 스택에 쌓이는 곳)
- slice: V30(S18 다녀온 뒤 다시 부르기)은 S18이 생긴 뒤인 단위 4에 둠

- 1: 해본 것 첫 쪽을 못 받으면 접어 두고 띠 "해보기를 불러오지 못했어요"를 띄움. 다시 펼치면 다시 부름 (spec에 규칙 없음)
- 1: 이미 보이는 목록의 새로 고침이 실패하면 옛 목록을 그대로 둠. LoadError는 처음 불러오기 실패에만 (서재와 같은 모양)
- 2: 실패 띠(체크, 지우기, 해본 것 불러오기, 되살리기)는 모두 2초 뒤 숨김 (spec은 되살리기 실패만 2초를 적음)
- 2: 지우기 실패 띠가 앞서 지운 해보기의 "실행 취소"를 덮음. 띠는 하나만 둠 (spec Decisions "띠는 하나만")
- 3: 경로 값 `AppRoute`는 enum이 아니라 `screen`·`id`를 가진 구조체로 두고 `HighlightRoute`를 그 별칭으로 둠. 있던 테스트가 `[HighlightRoute]`와 `HighlightRoute(highlightId:)`로 경로를 비교해서 (spec 놓는 곳의 `.book(id)` 등은 정적 함수로)
- 3: S18 상태 바꾸기 실패는 "바꾸지 못했어요. 다시 해 주세요"를 버튼 위에 보임. 고치는 중에는 상태 버튼과 삭제를 끔 (spec에 규칙 없음)
- 3: S18 삭제가 404면 상세를 "이 해보기를 찾을 수 없어요"로 바꾸고 띠는 없음 (목록의 404 규칙을 따름)
- 3: S13에서 연 해보기 줄은 같은 스택에 `.action`을 쌓음. 문장 탭과 복습 카드 스택도 같은 목적지를 씀

## Changes
- ship: 검사 2·V — #212·#213 테스트 커밋의 가짜 init에 인자를 끝 쉼표로 잇지 않고 `holdUpdates` 앞에 끼우고 상태는 `withLock`으로 더함(있던 줄 그대로), V29·V34 이름 첫머리를 `LIB-05`·`MY-06`으로. 테스트 커밋 이력을 다시 써 스택 브랜치만 강제 푸시(사람 승인)
- 6: 패키지는 409 `BOOK_DUPLICATE`에 `details.bookId`(문자열)가 있을 때만 `BookAddError.duplicate`를 던지고, `details`가 없거나 깨졌으면 전처럼 `APIError.server`를 던짐. 있던 ① V31(`details: null` → `APIError.server`)과 V32 대조군("`existingBookId` nil")이 같은 입력에 반대라, V32 대조군은 앱 쪽("책 보기" 없음)에서 확인함 (spec V32 대조군, LIB-03 줄)
- 4: `HighlightsAPI`에 `list(bookId:query:cursor:limit:)`를 더하고 기본 구현은 `limit`을 버림. 책 상세는 앱에서도 3줄로 자름
- 1: 해보기 패키지 메서드는 `APIService`의 `HighlightEditAPI.delete(id:)`·`HighlightDetailAPI.detail(id:)`와 이름이 겹치지 않게 뒤 단위에서 `actionDetail`·`deleteAction`·`restoreAction`으로 이름 붙임 (spec 놓는 곳의 `detail(id:)`, `delete(id:)`, `restore(id:)`)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 동시성: 다음 쪽 응답이 새로 고침 뒤에 붙음 | Medium | fixed | 다음 쪽·해본 것 첫 쪽에도 불러오기 번호 검사 | 1 |
| 해본 것 첫 쪽 실패 뒤 다시 시도할 길 없음 | Medium | fixed | 접어 두어 다시 펼치면 다시 부름 | 1 |
| 다음 쪽 실패가 조용함 | Medium | kept | 끝 줄이 다시 보이면 다시 부름. 목록은 그대로라 데이터가 어긋나지 않음 | 1 |
| 새로 고침 실패·체크 실패 띠가 남음 | Low | kept | spec에 규칙 없음. 단위 2의 띠 시간 규칙과 함께 봄 | 1 |
| `isLoadingMore`를 두 목록이 같이 씀 | Low | kept | 줄이 다시 보이면 이어 받음 | 1 |
| 띠 타이머가 잠에서 깬 뒤 새 띠를 지울 수 있음 | Medium | fixed | 잠 뒤 `Task.isCancelled` 확인 | 2 |
| 지우기 404가 앞 띠의 실행 취소를 없앰 | Medium | fixed | 404는 띠를 건드리지 않음 | 2 |
| 지우는 중 다시 불러오면 실패 때 같은 줄이 둘 | Medium | fixed | 되돌릴 때 이미 있으면 넣지 않음 | 2 |
| 지우는 중 다시 불러온 응답에 지운 줄이 남음 | Low | kept | 다음 불러오기에 서버 상태로 맞춰짐 | 2 |
| 되살린 뒤 다시 불러오기 실패가 조용함 | Low | kept | 다음에 탭이 보일 때 맞춰짐 | 2 |
| 체크 중인 줄의 밀어서 삭제를 말없이 무시 | Low | kept | 체크 응답이 곧 끝남 | 2 |
| S18 상태 바꾸기 실패가 조용함 | Medium | fixed | 실패 문구를 보임 | 3 |
| S18 문구 저장과 상태 바꾸기 PATCH가 겹침 | Medium | fixed | 고치는 중 상태 버튼을 끄고, 상태 요청 중 저장을 끔 | 3 |
| 고치는 중 삭제·상태 버튼이 입력을 버림 | Medium | fixed | 고치는 중 둘 다 끔 | 3 |
| S18에서 돌아와도 S14가 옛 문구·상태 | Medium | fixed | 경로가 비면 다시 부름 | 3 |
| 다른 탭 스택에서 S18 삭제 뒤 되살릴 길 없음 | Medium | kept | 띠는 해보기 목록에만 있음. Read first에 올림 | 3 |
| `highlightId`가 어느 화면이든 `id`를 돌려줌 | Low | kept | 옛 이름 호환. 새 코드는 `screen`·`id`를 씀 | 3 |
| S18·S13에서 돌아와도 책 개수와 문장 3줄은 옛 값 | Medium | kept | V30은 해보기 두 요청만 다시 가는 것을 판정함. 책 상세를 다시 열면 맞춰짐 | 4 |
| 책 상세의 문장·해보기 요청 실패가 조용히 칸을 숨김 | Medium | kept | spec에 부분 실패 규칙 없음. 책 요청 실패만 LoadError | 4 |
| 모두 보기에서 돌아와도 해보기를 다시 부름 | Low | kept | 요청 2개가 더 갈 뿐 화면은 맞음 | 4 |
| 서재 스택에서 연 해보기 목록에서 지우면 띠 없음 | Low | kept | 단위 3의 "띠는 해보기 탭 목록에만"과 같음 | 4 |
| 지운 뒤 경로 되감기와 서재 다시 부르기가 뷰 연결에만 있음 | Medium | kept | `bookDeleted`가 `.book(id)`부터 지우고, 서재는 경로가 비면 `onAppear`. 모델 테스트가 닿지 않아 Not tested에 적음 | 5 |
| 지우기가 저장·상태 바꾸기 중에도 갈 수 있음 | Medium | fixed | `confirmDelete`도 `isBusy`로 막음 | 5 |
| 지우기 실패 문구가 다른 성공 뒤에도 남음 | Low | fixed | 고치기·상태 바꾸기·지우기 시작에서 두 오류를 지움 | 5 |
| PATCH 404(다른 곳에서 지운 책)가 일반 실패 문구 | Low | kept | spec에 규칙 없음. 다시 열면 "이 책을 찾을 수 없어요" | 5 |
| 길이를 `String.count`로 셈 | Low | kept | 책 추가 시트와 같음. 어긋나면 서버 422 `message`를 보임 | 5 |
| `details.bookId`로 남의 책 ID가 앱에 닿나 | Low | kept | 서버가 내 책에서만 찾아 싣고, 남의 ID는 `GET /books/{id}`가 404 | 6 |
| 옮겨진 주석(`bookAdded`) | Low | fixed | 제자리로 옮김 | 6 |

## Not tested
- 6: "책 보기" 버튼이 시트에 그려지는지, 시트 닫힘과 경로 쌓기가 겹칠 때의 화면, 제목을 고친 뒤 `duplicateBookId`가 지워지는지
- 5: 뷰 연결(메뉴, 확인의 취소·지우기, 알림 "확인", 시트 닫기, `bookDeleted`의 경로 되감기, 서재의 `path.isEmpty` 다시 부르기), 길이 상한으로 저장 꺼짐, 요청 중 메뉴 꺼짐, 상태·지우기 연결 실패 문구
- 4: 뷰 연결("모두 보기" `NavigationLink`가 `MySentencesView(bookId:)`·`BookActionListView`를 여는지, 탭 바 숨김, `AppRouteDestination`의 `.book` 매핑, `hasAppeared` 복귀). 연결이 틀려도 V23, V24는 통과함
- 3: 뷰 연결(`actionDeleted` 환경값 → `ActionDetailView` → 모델, `ActionRow` 누르기, `AppRouteDestination`의 `.action` 매핑, S13 `onSelectAction`), 스택에서 돌아올 때 다시 부르기, 고친 뒤 취소, 서버 422 `message`에 문구가 섞여 오는 경우
- 1: 뷰 연결(`.onAppear`의 탭 복귀, `.refreshable`, 접기·펼치기, 띠)은 모델 메서드를 직접 불러 확인함. 뷰가 잘못 이어도 통과함
- 1: 다음 쪽과 새로 고침이 겹치는 경우, 해본 것 다음 쪽(done cursor), 체크 뒤 헤더 수가 그대로인 것
- 2: 새 띠가 4초를 다시 세는지(V12는 문구와 restore 대상만 봄), 스와이프·"실행 취소" 버튼의 뷰 연결, 해본 것을 되살린 뒤 해본 것 다시 부르기, 되살린 뒤 띠 없음
