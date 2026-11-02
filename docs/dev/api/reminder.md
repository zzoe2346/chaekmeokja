# 복습 API

- 기획 문서: [`product/features/reminder.md`](../../product/features/reminder.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)

## 복습: 오늘의 문장

오늘의 복습 문장은 매일 새벽 배치가 사용자마다 하나씩 골라 `REVIEWS` 행(날짜, 문장)으로 만들어 둡니다. 서재의 `todayReview`와 푸시는 같은 행을 쓰고, 푸시는 사용자가 정한 시각에 스케줄러가 보냅니다(RVW-01, RVW-04, P-RVW-03).

- 푸시 본문: `{ "aps": { "alert": { "title": "예전에 먹은 문장, 다시 꺼내 볼까요?", "body": "질문은 답보다 오래 남는다" } }, "reviewId": "rv_...", "highlightId": "hl_..." }`. 미리보기 숨김이면 `title`만 "오늘의 문장이 도착했어요"로 보내고 `body`는 비운다(RVW-02).
- 앱은 푸시의 `highlightId`로 복습 카드를 열고 내용은 `GET /highlights/{highlightId}`로 그린다. `reviewId`는 열기 이벤트(`review_opened`) 집계에 쓴다(결정 D18).

- 고르는 규칙: 그 사용자의 `confirmed` 문장 중 `REVIEWS` 행이 한 번도 없는 문장을 먼저(먼저 남긴 순), 없으면 마지막 `REVIEWS.review_date`가 가장 오래된 것(P-RVW-03).
  - "복습했다" = `REVIEWS` 행이 만들어진 것(뽑힌 날). 열어 봤는지는 보지 않는다.
  - 배치가 새벽(사용자 시간대 기준)에 도므로 그날 남긴 문장은 다음 날부터 후보가 된다. 따로 최소 간격은 없다.
  - 그날 오늘의 문장을 지우면 그 `REVIEWS` 행은 없는 것으로 보고, 푸시를 보내지 않으며 서재 `todayReview`는 `null`이다. 다른 문장을 다시 고르지 않는다.
- 복습 응답 API는 없다(2026-10-28 결정). 카드를 열었는지는 `review_opened` 이벤트로만 센다.
