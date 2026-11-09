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

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
