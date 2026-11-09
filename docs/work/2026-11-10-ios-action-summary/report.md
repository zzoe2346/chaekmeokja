# Report: 해보기 제안과 독서 완료 요약 화면

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: finish `Idempotency-Key`는 본문마다 하나, 화면 모델에만 둠 (spec Decisions, 위험: 중복)
- design: 409 `SUGGESTION_IN_PROGRESS`에 저절로 다시 부르지 않음 (spec Decisions, 위험: 동시성)
- design: 외 3개는 spec Decisions

## Assumptions

- slice: V20b(다시 연 S10의 남은 횟수 글)를 단위 2가 아니라 다시 제안 단위 4에 둠 (남은 횟수 글이 단위 4에서 처음 생김)
- slice: V26b를 알림 묻기 단위 6에 둠 (판정 끝이 `GET /me` 1번이라 단위 5만으로는 통과할 수 없음)
- slice: V21(첫 제안 503과 넘기기)을 불러오기 단위 2에 둠 (503 화면과 finish 없는 넘기기가 불러오기 응답에서 처음 나옴)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
