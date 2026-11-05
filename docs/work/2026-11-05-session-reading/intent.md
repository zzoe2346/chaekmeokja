# Intent: 독서 세션 시작·끝·자동 종료

## Problem

- 서재와 책은 서버에 있지만, 책을 골라 독서를 시작하고 끝내는 API가 없다. 독서 중 화면(S05)을 그릴 수 없다.
- 끝내기를 잊은 세션을 닫아 주는 장치가 없다.
- library가 세션이 생기면 하기로 넘긴 일이 남아 있다: `GET /library`의 `openSession`, 책 상세의 `sessions`, `409 BOOK_HAS_OPEN_SESSION`, 시작할 때 `last_read_at`, 다 읽은 책으로 시작하면 `reading`, 책을 지우면 세션도 지우기([`2026-11-04-book-library`](../2026-11-04-book-library/spec.md) Deferred).
- 근거: 옛 기획 [`2026-10-30-session-capture`](../2026-10-30-session-capture/spec.md)의 SES-01~04·P-SES-01·02, 로드맵 4번 "SES 먼저"

## Outcome

- 앱이 책을 골라 독서를 시작하고, 타이머와 사진 수를 보여 주고, 독서를 끝낼 수 있다.
- 앱을 열 때 열린 세션이 있으면 서재 대신 독서 중 화면으로 갈 수 있다.
- 잊은 세션은 6시간에서 끊겨 끝나 있다.
- 촬영(CAP)은 이 세션에 사진을 붙이기만 하면 된다. 세션 응답 모양은 바뀌지 않는다.

## Done when

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| SES-01 | 사용자는 책을 골라 독서를 시작한다 | `POST /sessions`가 세션을 만들고 그 책의 `last_read_at`을 시작 시각으로 고친다. 다 읽은 책이면 `reading`으로 돌린다. 열린 세션이 이미 있으면 `409 SESSION_ALREADY_OPEN`과 그 세션 ID. 동시에 두 번 보내도 열린 세션은 하나(P-SES-01) |
| SES-01 | 앱은 열 때 열린 세션으로 바로 간다 | `GET /library`의 `openSession`이 열린 세션 `{ id, bookId, startedAt, photoCount }`, 없으면 `null` |
| SES-02 | 사용자는 읽는 중에 사진 수와 읽은 시간을 본다 | `GET /sessions/{id}`가 상태, 시작 시각, 사진 수를 준다. 이번에는 사진 수가 항상 0 |
| SES-03 | 사용자는 독서를 끝낸다 | `POST /sessions/{id}/end`가 세션을 닫고 읽은 시간을 준다. 사진이 없으니 `done`. 이미 끝난 세션에 다시 불러도 같은 결과 |
| SES-04 | 끝내기를 잊은 세션은 저절로 끝난다 | 시작 후 6시간이 지난 뒤의 모든 조회에서 그 세션은 `done`이고 `endedAt = startedAt + 6시간`, 읽은 시간 6시간(P-SES-02) |
| LIB-04 | 사용자는 책 상세에서 그 책의 세션들을 본다 | `GET /books/{id}`의 `sessions`가 세션마다 날짜와 읽은 시간을 준다. 남긴 문장 수는 highlights 때 채운다 |
| LIB-05 | 읽는 중인 책은 지워지지 않고, 지운 책의 세션은 사라진다 | 열린 세션이 있는 책을 지우면 `409 BOOK_HAS_OPEN_SESSION`. 끝난 세션만 있는 책을 지우면 세션도 함께 지워진다 |
| — | 남의 세션에는 닿지 않는다 | 다른 사용자의 세션·책 ID로 시작·조회·끝내기를 하면 `404 NOT_FOUND` |

## Out of scope

- 촬영과 사진 업로드(CAP-01~06), 사진이 있으면 `reviewing`으로 가는 길: 다음 CAP 폴더(ADR 0011·0012 채택 뒤)
- 이벤트 `session_started`·`session_ended`: 이벤트 모듈을 만들 때. `ended_reason`은 세션 행에 남긴다
- 지운 계정의 데이터를 정리하는 예약 작업: CAP 폴더에서 사진 파일 정리와 함께
- 책 상세 세션의 남긴 문장 수: highlights
