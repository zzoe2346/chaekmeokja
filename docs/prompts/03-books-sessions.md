# 3. 서재·책·독서 세션 (LIB-01, 03~06, SES-01~04)

docs/dev/api/library.md, docs/dev/api/session-capture.md 중 세션 부분, docs/product/features/library.md와 session-capture.md의 LIB·SES, P-SES-01·02를 구현해. 먼저 계획을 보여 줘.

## 범위

- `GET /library` (지금은 `todayReview`, `recentHighlights`는 빈 값, `pending`은 빈 배열로 — 해당 기능 때 채운다. `finishedBookCount`는 이번에 채운다)
- `GET/POST /books`, `GET/PATCH/DELETE /books/{bookId}` (`PATCH status`는 `finished`·`reading` 둘 다)
- `POST /sessions`(다 읽은 책이면 `reading`으로 되돌림), `GET /sessions/{id}`, `POST /sessions/{id}/end`
- 세션 자동 종료 스케줄러: **시작 후 6시간**(P-SES-02). 읽은 시간은 그대로 6시간, `ended_reason = auto`. 활동 시각은 따지지 않는다
- 커서 페이지네이션 공통 유틸(`?cursor&limit`, 최대 50)

## 규칙 확인

- 사용자당 열린 세션은 1개(P-SES-01). **동시에 두 번 요청해도 1개만 생겨야 한다** — 어떻게 보장할지(부분 유니크 인덱스 등) 계획에 적어 줘
- 책 중복 판단: 앞뒤 공백·대소문자 무시, 제목+저자
- 진행 중 세션이 있는 책 삭제 → 409 `BOOK_HAS_OPEN_SESSION`
- `end`는 멱등: 이미 끝난 세션이면 현재 상태 그대로
- 끝내지 않은 되짚어 보기(`reviewing`)가 있어도 새 세션은 만들 수 있다. 막는 것은 `open`뿐

## 테스트

- 각 기능 ID의 완료 기준을 테스트로. 특히 SES-01 동시 요청 테스트(스레드 2개)와 SES-04 스케줄러 테스트(시간은 `Clock` 주입으로)
