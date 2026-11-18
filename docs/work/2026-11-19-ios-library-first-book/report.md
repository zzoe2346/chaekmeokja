# Report: 읽는 책이 없는 서재에 첫 책 카드

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: build 시작 조건: 고칠 머지된 테스트 EmptyAndLargeTextTests "MY-01 V14"의 판정 줄(서재 빈 상태 4줄)을 지워야 함, 사람 승인 필요
Reviewed: none

## Read first

- design: 추가와 세션 시작은 `BookAddModel`을 그대로 써서 두 번 누름을 막는다 (spec Decisions, 위험: 중복, 묻지 않음)

## Assumptions

- slice: 키보드 동작(V12, V14)과 화면 문서(V15)를 카드 단위와 나눠 둘째 단위로 둠 (뷰 수식어와 문서라 화면 모델 리뷰와 따로 보는 편이 쉬움)
- slice: 첫 책 카드 문구를 담는 이름을 `LibraryModel.firstBookCard`(`FirstBookCard`, `kind`·`title`·`message`)로 정함 (V1이 뷰 없이 문구를 확인하려면 모델 이름이 필요. 오늘의 문장 `todayCard`와 같은 방식)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
