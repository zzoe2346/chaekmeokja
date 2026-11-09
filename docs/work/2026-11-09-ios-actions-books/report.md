# Report: 해보기 목록·상세와 책 상세 화면

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 지운 책의 사진이 ②의 업로드 큐에 남아도 이 폴더는 건드리지 않고, 올리기 404면 ②가 버린다고 봄 (spec Decisions, 위험: 데이터정합)
- design: 두 번 누르기는 요청 중 버튼을 끄고, 줄 체크는 그 줄만 막음 (spec Decisions, 위험: 중복)
- design: 로그와 오류 설명에 해보기 문구·문장 본문을 넣지 않음 (spec Decisions, 위험: 데이터노출)

## Assumptions
- slice: 탭 스택 경로를 `HighlightRoute`에서 `AppRoute`(`.book`, `.action`, `.highlight`)로 바꾸고, 문장 탭과 복습 카드의 S13 해보기 줄도 `.action`으로 붙임 (spec 경로 표에 문장 탭이 없지만 MY-07은 S13의 해보기를 누르면 S18)
- slice: V33은 해보기 탭 스택(S18 → S13 → 해보기 줄)에서 확인함 (S13이 처음 같은 스택에 쌓이는 곳)
- slice: V30(S18 다녀온 뒤 다시 부르기)은 S18이 생긴 뒤인 단위 4에 둠

- 1: 해본 것 첫 쪽을 못 받으면 접어 두고 띠 "해보기를 불러오지 못했어요"를 띄움. 다시 펼치면 다시 부름 (spec에 규칙 없음)
- 1: 이미 보이는 목록의 새로 고침이 실패하면 옛 목록을 그대로 둠. LoadError는 처음 불러오기 실패에만 (서재와 같은 모양)
- 2: 실패 띠(체크, 지우기, 해본 것 불러오기, 되살리기)는 모두 2초 뒤 숨김 (spec은 되살리기 실패만 2초를 적음)
- 2: 지우기 실패 띠가 앞서 지운 해보기의 "실행 취소"를 덮음. 띠는 하나만 둠 (spec Decisions "띠는 하나만")

## Changes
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

## Not tested
- 1: 뷰 연결(`.onAppear`의 탭 복귀, `.refreshable`, 접기·펼치기, 띠)은 모델 메서드를 직접 불러 확인함. 뷰가 잘못 이어도 통과함
- 1: 다음 쪽과 새로 고침이 겹치는 경우, 해본 것 다음 쪽(done cursor), 체크 뒤 헤더 수가 그대로인 것
- 2: 새 띠가 4초를 다시 세는지(V12는 문구와 restore 대상만 봄), 스와이프·"실행 취소" 버튼의 뷰 연결, 해본 것을 되살린 뒤 해본 것 다시 부르기, 되살린 뒤 띠 없음
