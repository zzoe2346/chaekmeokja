# session-capture 인수 테스트 검토표

기능 문서: docs/product/features/session-capture.md · API: docs/dev/api/session-capture.md (상태 값·에러 코드·멱등성은 docs/dev/api/conventions.md, ADR 0010·0018)

공통 준비: 로그인한 사용자는 `support/AcceptanceTest.signUp`, 책은 `support/Books`, 성공만 필요한 세션·사진 사전 상태는 `support/Sessions`(library가 만든 것)로 만든다. 상태 코드·본문을 보는 요청은 같은 폴더의 `Capture`(테스트가 아닌 요청 모음)로 보낸다. 서버 시계는 저절로 흐르지 않는다. 시계를 1시간 넘게 움직인 테스트는 액세스 토큰이 만료되어 같은 사람으로 다시 로그인한다.

**흉내 낸 것과 고른 이유**

- **사진 저장소 → 실제 SeaweedFS 컨테이너**(`support/PhotoStorage`). docker-compose와 같은 이미지·태그를 Testcontainers로 띄운다(ADR 0018 "테스트에서 S3가 필요해지면 Testcontainers로 같은 이미지"). 가짜 HTTP 서버로 PUT을 다 받아 주면 "서버가 준 `uploadUrl`로 올라간다"를 확인하지 못한다. 진짜 저장소는 서명(SigV4)과 만료를 검사하고, 서명 없는 PUT은 403으로 거절한다(`support/PhotoStorageTest`가 이것을 본다). 컨테이너는 서버가 저장소 설정을 처음 읽을 때 뜨므로, 저장소를 쓰는 구현이 없는 지금은 뜨지 않는다.
  - 대가: 저장소는 presigned URL의 서명 시각을 **실제 시각**으로 검사한다(확인: 1시간 전 서명은 "Request has expired"로 403, 미래 서명은 받음). 그래서 실제로 파일을 올리는 테스트는 등록 전에 `PhotoStorage.useStorageTime()`으로 서버 시계를 실제 시각에 맞춘다. 서버가 주입한 `Clock`으로 서명하든 SDK 기본 시계로 서명하든 둘 다 통과한다.
- **자동 종료 → `TestClock` + 스케줄러 주기 단축 + 다시 불러 보기**(`support/Eventually`). 자동 종료는 요청 없이 서버 스케줄러가 해서 API로 바로 만들 수 없다. 시계를 6시간 움직이고, 인수 테스트에서만 0.2초로 줄인 스케줄러가 돌 때까지 10초 안에서 `GET /sessions/{id}`를 다시 부른다. "닫히지 않는다"는 스케줄러가 열 번 돌 시간(2초) 동안 계속 열려 있는지로 본다. 스케줄러를 테스트가 직접 부르려면 서버 클래스를 import해야 해서(인수 테스트 규칙 위반) 고르지 않았다.
- **동시 요청 → `support/Concurrently`**(스레드 여러 개를 래치로 한꺼번에 출발).

**ADR 채택에 기대는 테스트**: "표시" 칸에 **ADR 0011·0012 채택 뒤 확정**이라고 적은 줄. 업로드 완료(`POST /photos/{id}/uploaded`)가 작업을 큐에 넣고 `queued`를 돌려준다는 것은 작업 큐 설계(ADR 0011, 잠정)와 워커가 결과를 쓰는 방식(ADR 0012, 잠정)에 걸려 있다. 인수 테스트에는 워커가 없어 작업이 `queued`에 머문다고 보고 썼다. 큐 안쪽(임대, 재시도, 시간 초과)은 테스트하지 않는다. 멱등성은 ADR 0010이 이미 "채택"이라 이 표시를 달지 않았다(해석 15 참고).

## 대조표

| ID | 완료 기준(요약) | 테스트 | 확인하는 것(준비 → 요청 → 기대) | 경계값 | 표시 |
| --- | --- | --- | --- | --- | --- |
| SES-01 | 책을 고르면 세션이 만들어진다 | Ses01StartSessionTest | 책 추가 → `POST /sessions` → 201, `id`가 `se_`로 시작, `bookId`, `status` "open", `startedAt`·`lastActivityAt`은 지금, `endedAt`·`readSeconds` 키가 있고 null, `photoCount` 숫자 0 | | 해석 1 |
| SES-01 | 세션 다시 불러오기 | Ses01StartSessionTest | 시작 → `GET /sessions/{id}` → 200, 시작 응답과 같은 `id`·`bookId`·`status`·`startedAt` | | |
| SES-01 | 다른 책으로 또 시작 | Ses01StartSessionTest | 책 A로 시작 → 책 B로 시작 → 409 `SESSION_ALREADY_OPEN`, `details.sessionId`·`details.bookId`는 A의 세션 → A의 세션은 open | | |
| SES-01 | 같은 책으로 또 시작 | Ses01StartSessionTest | 시작 → 같은 책으로 시작 → 409 `SESSION_ALREADY_OPEN`, `details.sessionId`는 열린 세션 | | |
| SES-01 | 끝낸 뒤 다시 시작 | Ses01StartSessionTest | 시작 → 10분 뒤 끝냄 → 같은 책으로 시작 → 201, 다른 ID, open | | |
| SES-01 | 끝내지 않은 되짚어 보기가 있어도(REV-13) | Ses01StartSessionTest | 사진 1장 찍고 끝냄(reviewing) → 다른 책으로 시작 → 201 open, 이전 세션은 reviewing | | |
| SES-01 | 다 읽은 책으로 시작 | Ses01StartSessionTest | 책을 `status: finished`로 → 그 책으로 시작 → 201 → 책 상세 `status` "reading" | | |
| SES-01 | bookId 필수 | Ses01StartSessionTest | 빈 본문으로 시작 → 422 `VALIDATION_FAILED` → 다른 책으로 시작은 201(세션이 생기지 않았다) | | 해석 2 |
| SES-01 | 없는 책 | Ses01StartSessionTest | `bk_doesnotexist`로 시작 → 404 `NOT_FOUND` | | 해석 2 |
| SES-01 | 남의 책 | Ses01StartSessionTest | A의 책으로 B가 시작 → 404 `NOT_FOUND` → B의 자기 책 시작은 201 | | 해석 2 |
| SES-01 | 남의 세션 | Ses01StartSessionTest | A의 세션을 B가 `GET` → 404 `NOT_FOUND` | | |
| SES-01 | 없는 세션 | Ses01StartSessionTest | `se_doesnotexist`를 `GET` → 404 `NOT_FOUND` | | |
| SES-01 | 로그인이 필요하다 | Ses01StartSessionTest | 토큰 없이, 발급하지 않은 토큰으로 `POST /sessions`, `GET /sessions/{id}` → 모두 401 `UNAUTHORIZED` | | |
| P-SES-01 | 다른 책 5권으로 동시에 시작 | PSes01OneOpenSessionTest | 책 5권 → 시작 요청 5개 동시 → 201 하나, 나머지 4개는 409 `SESSION_ALREADY_OPEN`이고 `details.sessionId`·`bookId`는 만들어진 세션 | 5개 동시 | |
| P-SES-01 | 같은 책으로 동시에 시작 | PSes01OneOpenSessionTest | 같은 책 시작 5개 동시 → 201 하나, 나머지 4개는 409 `SESSION_ALREADY_OPEN`이고 `details.sessionId`는 만들어진 세션 → 한 번 더 시작 → 409 `SESSION_ALREADY_OPEN`, `details.sessionId`는 만들어진 세션 | 5개 동시 | |
| P-SES-01 | 사용자마다 따로 | PSes01OneOpenSessionTest | A가 읽는 중 → B가 시작 → 201 | | |
| SES-02 | 사진 수 | Ses02ReadingProgressTest | 시작 → 사진 등록(파일은 안 올림) → `photoCount` 1 → 하나 더 → 2 | | 해석 1 |
| SES-02 | 시간은 시작 시각 기준 | Ses02ReadingProgressTest | 시작 → 40분 뒤 사진 등록 → `GET` → `startedAt`은 시작 시각 그대로, open, `readSeconds` null | | 해석 1 |
| SES-03 | 사진 0장이면 done | Ses03EndSessionTest | 시작 → 25분 뒤 `end {}` → 200, 같은 `id`, `status` "done", `endedAt`은 25분 뒤 시각, `readSeconds` 1500 → `GET`도 done·1500 | | 해석 3 |
| SES-03 | 사진 1장 이상이면 reviewing | Ses03EndSessionTest | 사진 1장 등록 → 10분 뒤 끝냄 → 200, `status` "reviewing", `photoCount` 1 → `GET`도 reviewing | | 해석 3 |
| SES-03 | 앱이 보낸 끝난 시각 | Ses03EndSessionTest | 시작 → 30분 뒤 `end { endedAt: 시작+20분 }` → `endedAt`은 시작+20분, `readSeconds` 1200 | | 해석 3 |
| SES-03 | 시작보다 앞선 끝난 시각 | Ses03EndSessionTest | 시작 → 5분 뒤 `endedAt: 시작-1초` → 422 `VALIDATION_FAILED` → 세션 open | 시작-1초 거절 | 해석 3 |
| SES-03 | 시작과 같은 끝난 시각 | Ses03EndSessionTest | 시작 → 5분 뒤 `endedAt: 시작` → 200, `endedAt`은 시작, `readSeconds` 0 | 딱 시작 시각 | 해석 3 |
| SES-03 | 두 번 끝내기(멱등) | Ses03EndSessionTest | 15분 뒤 끝냄 → 10분 뒤 또 끝냄 → 200, 처음과 같은 `status`·`endedAt`, `readSeconds` 900 | | |
| SES-03 | 동시에 끝내기 | Ses03EndSessionTest | 12분 뒤 서로 다른 `endedAt`(시작+10분+0~4초)으로 끝내기 5개 동시 → 모두 200, 모든 응답과 `GET`의 `endedAt`이 하나로 같다, `GET` done | 5개 동시 | 해석 3 |
| SES-03 | 남의 세션 | Ses03EndSessionTest | A의 세션을 B가 끝냄 → 404 `NOT_FOUND` → A의 세션 open | | |
| SES-03 | 없는 세션 | Ses03EndSessionTest | `se_doesnotexist` 끝내기 → 404 `NOT_FOUND` | | |
| SES-03 | 로그인이 필요하다 | Ses03EndSessionTest | 토큰 없이, 발급하지 않은 토큰으로 끝내기 → 둘 다 401 `UNAUTHORIZED` | | |
| P-SES-02 | 6시간 1초 전 | Ses04AutoEndTest | 시작 → 시계 5시간 59분 59초 → 2초 동안 계속 `status` open, `endedAt` null | 5:59:59 열림 | 해석 4·6 |
| P-SES-02 | 딱 6시간 | Ses04AutoEndTest | 사진 없이 시작 → 시계 6시간 → 10초 안에 `status` done, `endedAt`은 시작+6시간, `readSeconds` 21600 | 6:00:00 닫힘 | 해석 4·6 |
| SES-04 | 사진 있는 세션을 잊음 | Ses04AutoEndTest | 사진 1장 → 시계 8시간 → reviewing, `endedAt`은 시작+6시간(8시간 아님), `readSeconds` 21600, `photoCount` 1 | | 해석 6 |
| SES-04 | 활동은 따지지 않는다 | Ses04AutoEndTest | (실제 시각) 사진 등록·저장소에 PUT → 5시간 59분 뒤 업로드 완료 202 → 1분 더 → reviewing, `endedAt`은 시작+6시간 | | 해석 6, ADR 0011·0012 채택 뒤 확정 |
| SES-04 | 닫힌 뒤 다시 시작 | Ses04AutoEndTest | 사진 1장 → 7시간 → reviewing이 될 때까지 → 같은 책으로 시작 → 201 다른 ID, 닫힌 세션은 reviewing 그대로 | | 해석 6 |
| SES-04 | 닫힌 세션은 서재 이어서 하기에 | Ses04AutoEndTest | 사진 1장 → 7시간 → 10초 안에 `GET /library`의 `pending` 세션 ID가 그 세션 하나, `openSession` null | | 해석 6 |
| SES-04 | 닫힌 세션에 끝내기 | Ses04AutoEndTest | 사진 없이 → 7시간 → done이 될 때까지 → `end {}` → 200, done, `endedAt` 시작+6시간, `readSeconds` 21600 | | 해석 6 |
| P-SES-02 | 스케줄러보다 끝내기가 먼저 | Ses04AutoEndTest | 시작 → 7시간 → 바로 `end {}` → 200, `endedAt` 시작+6시간, `readSeconds` 21600 | 최대 6시간 | 해석 5 |
| P-SES-02 | 스케줄러보다 새 시작이 먼저 | Ses04AutoEndTest | 시작 → 7시간 → 바로 같은 책으로 시작 → 201, 지난 세션은 done | | 해석 5 |
| CAP-01 | 사진 등록 | Cap01RegisterPhotoTest | 시작 → 사진 등록 → 201, `photoId`가 `ph_`로 시작, `uploadUrl`이 http로 시작, `uploadHeaders["Content-Type"]` "image/jpeg", `expiresAt`은 지금+10분 | 10분 | 해석 8 |
| CAP-01 | 사진마다 따로 | Cap01RegisterPhotoTest | 사진 2장 등록 → 서로 다른 `photoId`와 `uploadUrl` | | 해석 8 |
| CAP-01 | 선택 항목 | Cap01RegisterPhotoTest | `pageNumber`·`clientOcr` 없이 1장, 함께 1장 → 둘 다 201, `photoCount` 2 | | |
| CAP-01 | 딱 8MB | Cap01RegisterPhotoTest | `byteSize` 8388608 → 201 | 딱 8MB | 해석 9 |
| CAP-01 | 8MB 초과 | Cap01RegisterPhotoTest | `byteSize` 8388609 → 413 `PHOTO_TOO_LARGE` → `photoCount` 0 | 8MB+1 거절 | 해석 9 |
| CAP-01 | 등록 본문 검증 | Cap01RegisterPhotoTest | `shotOrder` 없음, `contentType` "image/heic" → 각각 422 `VALIDATION_FAILED` → `photoCount` 0 | | 해석 10 |
| CAP-01 | 꼬리표 필수 | Cap01RegisterPhotoTest | `Idempotency-Key` 없이 등록 → 400 `BAD_REQUEST` → `photoCount` 0 | | 해석 10 |
| CAP-01 | 없는 세션 | Cap01RegisterPhotoTest | `se_doesnotexist`에 등록 → 404 `NOT_FOUND` | | |
| CAP-01 | 남의 세션 | Cap01RegisterPhotoTest | A의 세션에 B가 등록 → 404 `NOT_FOUND` → A의 `photoCount` 0 | | |
| CAP-01 | 로그인이 필요하다 | Cap01RegisterPhotoTest | 토큰 없이, 발급하지 않은 토큰으로 등록 → 둘 다 401 `UNAUTHORIZED` | | |
| CAP-04 | 업로드 주소로 올라간다 | Cap04BackgroundUploadTest | (실제 시각) 등록 → `uploadUrl`에 `uploadHeaders`를 붙여 PUT → 저장소 200 | | 해석 7 |
| CAP-04 | 업로드 완료 → 분석 대기 | Cap04BackgroundUploadTest | (실제 시각) 등록 → PUT → `POST /photos/{id}/uploaded` → 202, 같은 `photoId`, `status` "queued" | | 해석 13, ADR 0011·0012 채택 뒤 확정 |
| CAP-04 | 업로드 완료 두 번 | Cap04BackgroundUploadTest | 위처럼 202 → 또 알림 → 202, 같은 `photoId`, `status` "queued" | | 해석 13, ADR 0011·0012 채택 뒤 확정 |
| CAP-04 | 파일 없이 업로드 완료 | Cap04BackgroundUploadTest | (실제 시각) 등록만 → 업로드 완료 → 409 `UPLOAD_NOT_FOUND` → PUT → 다시 알림 → 202 | | ADR 0011·0012 채택 뒤 확정 |
| CAP-04 | 활동 시각 갱신 | Cap04BackgroundUploadTest | (실제 시각) 시작·등록·PUT → 5분 뒤 업로드 완료 → `GET`의 `lastActivityAt`은 그 시각, `startedAt` 그대로, open | | 해석 1·13, ADR 0011·0012 채택 뒤 확정 |
| CAP-04 | 없는 사진 | Cap04BackgroundUploadTest | `ph_doesnotexist` 업로드 완료 → 404 `NOT_FOUND` | | |
| CAP-04 | 남의 사진 | Cap04BackgroundUploadTest | A의 사진을 B가 업로드 완료 → 404 `NOT_FOUND` | | |
| CAP-04 | 로그인이 필요하다 | Cap04BackgroundUploadTest | 토큰 없이, 발급하지 않은 토큰으로 업로드 완료 → 둘 다 401 `UNAUTHORIZED` | | |
| CAP-05 | reviewing 세션에 늦은 사진 | Cap05LatePhotoTest | 사진 1장 → 끝냄(reviewing) → 5분 뒤 `replacesPhotoId` 없이 등록 → 201 → reviewing 그대로, `photoCount` 2 | | |
| CAP-05 | 0장으로 끝낸 세션에 늦은 사진 | Cap05LatePhotoTest | 30분 읽고 끝냄(done) → 10분 뒤 등록 → 201 → `status` reviewing, `photoCount` 1, `endedAt` 그대로, `readSeconds` 1800 | | 해석 16 |
| CAP-05 | 자동 종료된 세션에 늦은 사진 | Cap05LatePhotoTest | 사진 없이 시작 → 6시간 → done이 될 때까지 → 하루 뒤 등록 → 201 → reviewing, `endedAt` 시작+6시간 | | 해석 6·16 |
| CAP-05 | 늦은 사진도 올라간다 | Cap05LatePhotoTest | (실제 시각) 사진 1장 → 끝냄 → 늦은 사진 등록 → PUT 200 → 업로드 완료 → 202 queued | | ADR 0011·0012 채택 뒤 확정 |
| P-CAP-03 | 같은 꼬리표 다시 | PCap03IdempotencyTest | 꼬리표 K로 등록 → 같은 K·같은 본문 → 201, 같은 `photoId`, `uploadUrl` 있음, `photoCount` 1 | | 해석 14 |
| P-CAP-03 | 며칠 뒤 같은 꼬리표 | PCap03IdempotencyTest | K로 등록 → 끝냄 → 3일 뒤 같은 K → 201, 같은 `photoId`, `expiresAt`은 지금+10분, `photoCount` 1 | 3일 | 해석 14 |
| P-CAP-03 | 같은 꼬리표 다른 본문 | PCap03IdempotencyTest | K로 1번 사진 → 같은 K로 `shotOrder` 2 → 422 `IDEMPOTENCY_KEY_REUSED`, `photoCount` 1 | | |
| P-CAP-03 | 같은 꼬리표 동시에 | PCap03IdempotencyTest | 같은 K 등록 5개 동시 → 각각 201(모두 같은 `photoId`) 또는 409 `IDEMPOTENCY_IN_PROGRESS`, 201이 하나 이상, `photoCount` 1 | 5개 동시 | 해석 14 |
| P-CAP-03 | 동시 요청 뒤 다시 보내기 | PCap03IdempotencyTest | 같은 K 5개 동시(409가 섞였는지는 보지 않는다) → 같은 K로 한 번 더 → 201, 그 사진의 `photoId` | | 해석 14 |
| P-CAP-03 | 꼬리표는 사용자마다 | PCap03IdempotencyTest | A와 B가 같은 K로 각자 세션에 등록 → 둘 다 201, 다른 `photoId` | | |
| P-CAP-04 | 딱 50장 | PCap04PhotoLimitTest | `GET /app-config`의 `maxPhotosPerSession`(50인지도 본다) → 49장 → 50장째 201 → `photoCount` 50 | 딱 50 | |
| P-CAP-04 | 51장째 | PCap04PhotoLimitTest | 50장 → 51장째 → 409 `PHOTO_LIMIT_REACHED`, `photoCount` 50 | 51 거절 | |
| P-CAP-04 | 늦은 사진도 센다 | PCap04PhotoLimitTest | 50장 → 끝냄 → 늦은 사진 → 409 `PHOTO_LIMIT_REACHED`, `photoCount` 50 | | |
| P-CAP-04 | 다시 찍기는 세지 않는다 | PCap04PhotoLimitTest | 50장 → 1번 사진을 `replacesPhotoId`로 다시 찍어 등록 → 201, `photoCount` 50 | | 해석 15 |
| P-CAP-04 | 동시에 제한 넘기 | PCap04PhotoLimitTest | 48장 → 서로 다른 사진 5장 동시 → 201 둘, 409 `PHOTO_LIMIT_REACHED` 셋, `photoCount` 50 | 5개 동시 | |
| P-CAP-04 | 세션마다 따로 | PCap04PhotoLimitTest | 50장 세션을 끝냄 → 새 세션 첫 사진 → 201, `photoCount` 1 | | |
| CAP-06 | 등록 때 쪽수 범위 | Cap06PageNumberTest | `pageNumber` 1, 9999로 등록 → 둘 다 201 | 1 / 9999 | 해석 11 |
| CAP-06 | 등록 때 쪽수 밖 | Cap06PageNumberTest | `pageNumber` 0, 10000으로 등록 → 각각 422 `VALIDATION_FAILED` | 0 / 10000 거절 | 해석 11 |
| CAP-06 | 쪽수 넣고 고치기 | Cap06PageNumberTest | 사진 → `PATCH /photos/{id}` 158, 1, 9999 → 모두 200 | 1 / 9999 | 해석 11 |
| CAP-06 | 쪽수 지우기 | Cap06PageNumberTest | 158쪽으로 등록 → `PATCH { pageNumber: null }` → 200 | | 해석 11 |
| CAP-06 | 고칠 때 쪽수 밖 | Cap06PageNumberTest | `PATCH` 0, 10000 → 각각 422 `VALIDATION_FAILED` | 0 / 10000 거절 | 해석 11 |
| CAP-06 | 없는 사진 | Cap06PageNumberTest | `ph_doesnotexist` `PATCH` → 404 `NOT_FOUND` | | |
| CAP-06 | 남의 사진 | Cap06PageNumberTest | A의 사진을 B가 `PATCH` → 404 `NOT_FOUND` | | |
| CAP-06 | 로그인이 필요하다 | Cap06PageNumberTest | 토큰 없이, 발급하지 않은 토큰으로 `PATCH` → 둘 다 401 `UNAUTHORIZED` | | |

## 해석

### 해석 1 (SES-01·02 세션 응답 모양, photoCount, lastActivityAt)
- 문서: `GET /sessions/{id}` 예시 `{ id, bookId, status, startedAt, lastActivityAt, endedAt, photoCount, readSeconds }`. `POST /sessions`는 "201 + 세션". `lastActivityAt`은 "업로드 완료 때 갱신(기록용)"
- 이렇게 옮김: 시작·조회·끝내기 응답이 모두 이 모양이다. 아직 없는 값(`endedAt`, `readSeconds`)도 키를 빼지 않고 null. 열린 세션의 `readSeconds`는 null(앱이 `startedAt`으로 계산). `lastActivityAt`은 처음에 `startedAt`과 같고 업로드 완료 때 그 시각으로 바뀐다. `photoCount`는 **등록한** 사진 수다(파일을 올리기 전에도 센다, library 해석 10과 같다)
- 다른 해석: `photoCount`는 업로드 완료된 사진만 센다. `lastActivityAt`은 업로드가 없으면 null. 열린 세션의 `readSeconds`는 지금까지 흐른 시간
- 사람의 답: (머지 전에 채운다)

### 해석 2 (SES-01 시작 요청의 에러)
- 문서: `POST /sessions`의 에러는 `SESSION_ALREADY_OPEN`만 있다
- 이렇게 옮김: `bookId`가 없으면 422 `VALIDATION_FAILED`. 없는 책·다른 사용자의 책은 404 `NOT_FOUND`(남의 책은 있는지조차 알리지 않는다, 다른 기능과 같다)
- 다른 해석: 없는 책은 422 `VALIDATION_FAILED`(본문의 값이 틀림). 남의 책은 403 `FORBIDDEN`
- 사람의 답: (머지 전에 채운다)

### 해석 3 (SES-03 끝내기 응답과 endedAt 검증)
- 문서: "`end`는 `{ endedAt }`(앱의 시각, 없으면 서버 시각)를 받고 … 이미 끝난 세션에 다시 부르면 현재 상태를 그대로 돌려준다." 응답 상태 코드와 `endedAt` 검증은 없다
- 이렇게 옮김: 200 + 세션(조회와 같은 모양). 앱이 보낸 `endedAt`을 그대로 쓰고 `readSeconds = endedAt − startedAt`(초). `endedAt`이 `startedAt`보다 앞이면 422 `VALIDATION_FAILED`, 딱 같으면 200·`readSeconds` 0. 서로 다른 `endedAt`으로 동시에 여러 번 와도 하나의 끝난 시각으로 정해지고(먼저 끝낸 것이 이긴다, 나머지는 멱등 응답) 모든 응답이 그 값을 준다
- 테스트하지 않음: 앱의 `endedAt`이 서버 시각보다 미래인 경우(서버 시각으로 줄일지 422일지)
- 다른 해석: 앞선 `endedAt`은 `startedAt`으로 맞춘다(거절하지 않음). 응답은 204, 또는 상태만 `{ status }`
- 사람의 답: (머지 전에 채운다)

### 해석 4 (P-SES-02 경계: 딱 6시간)
- 문서: "시작 후 6시간이 지난 `open` 세션"(API), "시작 후 6시간"(정책 표)
- 이렇게 옮김: 시작 후 **딱 6시간 0초에** 닫힌다(`지금 ≥ startedAt + 6시간`). 5시간 59분 59초에는 열려 있다
- 다른 해석: 6시간을 넘긴 첫 순간(6시간 1초)부터 닫힌다(`지금 > startedAt + 6시간`). 어느 쪽이든 `endedAt`은 `startedAt + 6시간`
- 사람의 답: (머지 전에 채운다)

### 해석 5 (P-SES-02 스케줄러보다 요청이 먼저 올 때)
- 문서: "스케줄러로 같은 처리를 한다", "잊은 세션의 읽은 시간은 최대 6시간으로 끊긴다". 6시간이 지났는데 스케줄러가 아직 돌지 않은 세션에 요청이 오는 경우는 없다
- 이렇게 옮김: 6시간이 지난 세션은 스케줄러가 돌았든 아니든 이미 닫힌 것으로 본다. 7시간 뒤 `end`가 와도 `endedAt = startedAt + 6시간`, `readSeconds` 21600. 7시간 뒤 새 `POST /sessions`는 409가 아니라 201이고, 지난 세션은 done(사진이 있으면 reviewing)
- 다른 해석: 스케줄러가 돌기 전에 온 `end`는 요청 시각으로 닫는다(7시간). 스케줄러가 돌기 전의 `POST /sessions`는 409 `SESSION_ALREADY_OPEN`
- 한계: 스케줄러가 0.2초마다 돌아서, 시계를 움직이고 다시 로그인하는 사이에 스케줄러가 먼저 닫을 수 있다. 그래서 두 테스트(`lateEndIsCappedAtSixHours`, `expiredSessionDoesNotBlockStart`)는 "스케줄러보다 먼저"를 **보장하지 못한다.** 어느 순서로 와도 결과가 같아야 한다는 것만 묶고, 다른 해석대로 구현해도 대개 통과한다. 순서를 확실히 만들려면 스케줄러를 끈 설정으로 컨텍스트를 하나 더 띄워야 한다(테스트 시간이 늘어난다). 이렇게 둘지 정해 달라
- 사람의 답: (머지 전에 채운다)

### 해석 6 (SES-04 스케줄러 주기 설정 이름)
- 문서: 스케줄러 주기는 없다
- 이렇게 옮김: 서버는 자동 종료 스케줄러 주기를 `chaekmeokja.sessions.auto-end-interval`(Duration)에서 읽는다. 인수 테스트는 0.2초로 띄우고 10초 안에 닫히기를 기다린다. **이 이름은 인수 테스트가 잠기면 함께 잠긴다**(auth의 가짜 공급자 설정 이름과 같은 처리)
- 다른 해석: 다른 설정 이름. 또는 스케줄러 없이 읽을 때 6시간을 계산하는 방식(그래도 테스트는 통과하고 설정은 쓰이지 않는다)
- 사람의 답: (머지 전에 채운다)

### 해석 7 (CAP-04 저장소 설정 이름과 서명 시각)
- 문서: "발급받은 URL로 객체 저장소에 직접 올린다". 서버 설정 이름은 없다
- 이렇게 옮김: 서버는 저장소를 `chaekmeokja.storage.endpoint`(경로 방식 버킷), `region`, `bucket`, `access-key`, `secret-key`로 찾는다. **이 이름도 잠긴다**. 앱은 `uploadHeaders`의 헤더를 모두 붙여 PUT한다. 파일을 올리는 테스트는 서버 시계를 실제 시각에 맞춘다(위 "흉내 낸 것" 참고). 업로드 완료 때 서버가 저장소에 파일을 묻는 요청(HeadObject 등)은 SDK 기본 시계(실제 시각)로 서명한다고 본다. 주입한 `Clock`으로 서명하면 `Ses04AutoEndTest.activityDoesNotExtend`처럼 시계를 몇 시간 움직인 테스트에서 저장소가 시각 차이로 거절할 수 있다(확인하지 않음)
- 다른 해석: `S3_*` 환경 변수 이름을 그대로 설정 이름으로 쓴다. 가상 호스트 방식 버킷
- 사람의 답: (머지 전에 채운다)

### 해석 8 (CAP-01 등록 응답)
- 문서: 201 예시 `{ photoId, uploadUrl, uploadHeaders: { "Content-Type": "image/jpeg" }, expiresAt }`, 흐름도에 "uploadUrl(10분)"
- 이렇게 옮김: `expiresAt`은 서버 시각 + 정확히 10분. `uploadHeaders`의 키는 `Content-Type` 그대로(대소문자 포함). 사진마다 `uploadUrl`이 다르다
- 다른 해석: 10분은 대략값이라 `expiresAt`을 범위로만 본다. 헤더 키는 소문자
- 사람의 답: (머지 전에 채운다)

### 해석 9 (CAP-01 8MB)
- 문서: "긴 변 2048px JPEG, 최대 8MB. 넘으면 `413 PHOTO_TOO_LARGE`"
- 이렇게 옮김: 8MB = 8 × 1024 × 1024 = 8,388,608바이트. 등록 요청의 `byteSize`로 판단한다(딱 8,388,608은 받고 8,388,609는 413). 긴 변 2048px은 앱이 지키고 서버는 보지 않는다
- 다른 해석: 8MB = 8,000,000바이트. 크기를 업로드 완료 때 저장소의 실제 파일로 판단한다(그러면 등록은 201이고 업로드 완료가 413). presigned URL에 크기 제한을 건다
- 사람의 답: (머지 전에 채운다)

### 해석 10 (CAP-01 등록 검증)
- 문서: 필수·선택 칸 구분은 `pageNumber`(선택), `clientOcr`(선택), `replacesPhotoId`(다시 찍기 때)뿐. `Idempotency-Key`가 없을 때는 없다
- 이렇게 옮김: `shotOrder` 없음 → 422 `VALIDATION_FAILED`. `contentType`이 `image/jpeg`가 아니면 422(앱이 HEIC를 JPEG로 바꿔 보낸다). `Idempotency-Key` 헤더가 없으면 400 `BAD_REQUEST`(형식이 틀린 요청)
- 테스트하지 않음: `byteSize`·`blurScore`가 없거나 범위 밖(0 이하, 1 초과)인 경우, `shotOrder` 중복
- 다른 해석: 꼬리표 없음도 422 `VALIDATION_FAILED`. 꼬리표 없이도 받는다(멱등만 안 됨). `contentType`은 검사하지 않는다
- 사람의 답: (머지 전에 채운다)

### 해석 11 (CAP-06 쪽수)
- 문서: `PATCH /photos/{photoId}` `{ pageNumber }`(1~9999, null이면 지움). 응답 모양은 없고, 이 API 묶음에는 사진 한 장을 읽는 엔드포인트가 없다
- 이렇게 옮김: PATCH 성공은 200만 본다(settings·library와 같은 처리). 등록 때의 `pageNumber`에도 같은 범위(1~9999)를 적용한다. 고친 쪽수가 보이는지(사진 카드, 같은 사진에서 나온 문장의 쪽수)는 `GET /sessions/{id}/review`·문장 상세가 있어야 보여서 review·highlights 인수 테스트 몫으로 넘긴다
- 다른 해석: PATCH는 200 + 사진(`{ photoId, pageNumber }`) 또는 204. 등록 때는 범위를 보지 않는다
- 사람의 답: (머지 전에 채운다)

### 해석 12 (CAP-05 되짚어 보기를 마친 세션의 SESSION_CLOSED)
- 문서: "되짚어 보기를 마친 세션(`review/complete` 이후)에만 `409 SESSION_CLOSED`"
- 이렇게 옮김: **이 폴더에서 테스트하지 않는다.** `review/complete`는 분석 중인 사진이 있으면 `409 REVIEW_NOT_READY`라, 사진이 있는 세션을 마치려면 워커 결과가 필요하다. 사진 0장 세션을 `review/complete`로 마칠 수 있는지도 review 문서에 없다. review 인수 테스트(워커 결과를 만드는 지원 코드와 함께)가 "마친 세션에 사진 등록 → 409 `SESSION_CLOSED`"를 맡는 것으로 제안한다
- 다른 해석: 지금 지원 코드로 DB에 워커 결과를 직접 써서 여기서 테스트한다(ADR 0012의 테이블 모양에 기대게 된다)
- 사람의 답: (머지 전에 채운다)

### 해석 13 (CAP-04 업로드 완료 응답)
- 문서: "본문 없음 → `202 { photoId, status: queued }` … 이미 등록됐으면 현재 상태를 그대로 돌려준다"
- 이렇게 옮김: 처음과 두 번째 모두 202. 인수 테스트에는 워커가 없어 두 번째도 `queued`. `lastActivityAt`은 업로드 완료 때만 바뀐다(사진 등록 때는 보지 않았다)
- 다른 해석: 두 번째 알림은 200. 사진 등록 때도 `lastActivityAt`을 바꾼다
- 사람의 답: (머지 전에 채운다)

### 해석 14 (P-CAP-03 같은 꼬리표의 응답)
- 문서: "같은 `Idempotency-Key`로 다시 오면 같은 `photoId`와 새 `uploadUrl`을 준다"(API), 처리 중 같은 꼬리표는 `409 IDEMPOTENCY_IN_PROGRESS`(ADR 0010 3)
- 이렇게 옮김: 다시 온 요청도 201(첫 응답과 같은 모양). "새 `uploadUrl`"은 `expiresAt`이 다시 보낸 시각부터 10분인 것으로 본다(같은 초 안이면 서명 주소가 같을 수 있어 문자열이 다른지는 보지 않는다). 동시에 온 같은 꼬리표는 201(같은 사진) 또는 409 `IDEMPOTENCY_IN_PROGRESS`이고 어느 쪽이 몇 개인지는 정하지 않는다
- 테스트하지 않음: 같은 꼬리표·같은 본문을 **다른 세션** 경로로 보낸 경우(요청 지문에 경로가 들어가는지)
- 문서끼리 어긋남: conventions.md "멱등성"은 "24시간 안에"만 기억하고 "사진 등록만 예외로 같은 사진에 새 업로드 주소"라고 한다. 보관 기간 예외(사진이 있는 한)는 API 문서와 ADR 0010 5에만 있다. 테스트(3일 뒤 같은 photoId)는 우선순위가 높은 API 문서를 따랐다. conventions.md에 보관 기간 예외를 더할지 정해 달라
- 다른 해석: 다시 온 요청은 200. 동시에 온 같은 꼬리표는 409 없이 모두 201
- 사람의 답: (머지 전에 채운다)

### 해석 15 (P-CAP-04 다시 찍기와 사진 수, ADR 0010 상태)
- 문서: "세션당 50장을 넘으면 409 … 다시 찍기로 교체된 사진은 세지 않는다(결정 D12)". 교체는 "새 사진 분석이 끝나면" 이전 사진을 `replaced`로 둔다
- 이렇게 옮김: 50장인 세션에서도 `replacesPhotoId`가 있는 등록은 201이고, 분석 전에도 `photoCount`는 50 그대로다(한 자리를 바꾸는 것이라 새 사진을 더하지 않는다). 늦은 사진도 50장에 센다
- 다른 해석: 분석이 끝나 이전 사진이 `replaced`가 되기 전까지 `photoCount`는 51. 또는 50장에서는 다시 찍기도 막는다
- 참고: ADR 0010은 `docs/dev/decisions/0010-idempotency.md`에서 "상태: 채택"이라 멱등성 테스트에는 "채택 뒤 확정" 표시를 하지 않았다
- 사람의 답: (머지 전에 채운다)

### 해석 16 (CAP-05 늦은 사진이 와도 끝난 시각은 그대로)
- 문서: 0장으로 `done`이 된 세션에 사진이 오면 "받고 세션을 `reviewing`으로 되돌린다". 끝난 시각과 읽은 시간은 말하지 않는다
- 이렇게 옮김: `endedAt`과 `readSeconds`는 바뀌지 않는다(사용자가 끝낸 시각, 자동 종료면 시작 + 6시간). 상태만 `reviewing`으로 간다
- 다른 해석: 늦은 사진의 시각까지 `endedAt`을 늘린다. 또는 `endedAt`을 null로 되돌린다
- 사람의 답: (머지 전에 채운다)

## 앱 확인 대상

| ID | 무엇 | 서버 테스트로 못 하는 이유 |
| --- | --- | --- |
| SES-01 | 책 고르기 시트(마지막으로 읽은 책 맨 위, 읽는 중 최근 순, "다 읽은 책 N" 접힘, "새 책 추가"), 책이 없으면 S04로 가서 추가하면 바로 시작, 타이머, S05는 "독서 끝" 말고 나가는 길이 없음, 앱을 열 때 열린 세션이 있으면 S05, 409면 `details.sessionId`의 S05로 | 화면 구성과 이동(서버는 세션과 409 details만 준다) |
| SES-02 | 셔터를 누르면 사진 수가 바로 1 늘어남(앱이 셈), 앱을 내렸다 와도 `startedAt` 기준으로 시간 표시 | 화면 표시(서버는 등록한 사진 수와 시작 시각만 준다) |
| SES-03 | 끝낸 뒤 `reviewing`이면 되짚어 보기로, `done`이면 "오늘 N분 읽었어요" 후 서재로 | 화면 이동 |
| SES-04 | 다음에 앱을 열면 되짚어 보기를 이어 갈 수 있다(서재 "이어서 하기") | 화면 이동. 서버 쪽(서재 `pending`에 나오는지)은 대조표에 있다 |
| CAP-01 | 셔터 → 썸네일이 2.5초 보였다가 저절로 저장, 확인 버튼 없음(P-CAP-01) | 카메라 화면 |
| P-CAP-01 | 썸네일 2.5초(`GET /app-config`의 `thumbnailSeconds`) | 앱 동작. 서버가 내려주는 값(2.5)은 이미 구현된 `GET /app-config`라 pending 테스트로 두면 구현 없이 통과해서 여기서 쓰지 않았다 |
| CAP-02 | 썸네일이 떠 있는 동안 다시 찍기 → 그 사진은 버리고 같은 순서 자리에 새 사진 | 기기 안에서 끝난다(등록 전이라 서버는 모른다) |
| CAP-03 | 흐림 점수가 기준 미만이면 경고 카드(다시 찍기 · 그대로 쓰기), 괜찮으면 아무것도 없음 | 기기에서 판단한다. 서버는 `blurScore`를 받기만 한다 |
| P-CAP-02 | 흐림 판정 기준값 | 기기 판단, 기준값은 시험 촬영으로 정한다 |
| CAP-04 | 업로드를 기다리지 않고 다음 페이지를 찍는다(백그라운드 업로드) | 앱 동작 |
| CAP-05 | 실패한 업로드를 기기에 남겼다가 연결되면 같은 꼬리표로 다시 올림, 안 올라간 사진이 있으면 되짚어 보기 마치기·로그아웃을 기다리게 함(REV-15, SET-04) | 앱 동작(서버 쪽 늦은 사진·중복 방지는 대조표에 있다) |
| P-CAP-03 | 연결 복구 시 자동 재시도, 사진마다 꼬리표 만들기 | 앱 동작(서버의 중복 방지는 대조표에 있다) |
| CAP-06 | 촬영 중에는 쪽수를 묻지 않음, 되짚어 보기 사진 카드·문장 상세에서 쪽수 넣기·고치기, OCR 쪽수 미리 채우기, 쪽수가 없으면 찍은 순서 | 화면 구성. 쪽수가 문장에 반영되는지는 review·highlights 몫(해석 11) |
| P-CAP-05 | 사진 앱(카메라 롤)에 저장하지 않음, 설정 없음 | 기기 동작 |
| P-CAP-06 | 앱 전용 폴더에 photoId 이름으로 저장, 30일·500MB 캐시, 로그아웃·책 삭제·다시 찍기 때 지움 | 기기 저장소. `GET /app-config`의 `localPhotoCacheDays`·`localPhotoCacheMB` 값은 P-CAP-01과 같은 이유로 여기서 쓰지 않았다 |

## 코드까지 읽을 테스트

- 사람이 설계하는 영역(멱등성, ADR 0010): `PCap03IdempotencyTest` 전체, 특히 `concurrentSameKeyStoresOnePhoto`, `retryAfterBurstGetsPhoto`
- 사람이 설계하는 영역(작업 큐 경계, ADR 0011·0012 채택 뒤 확정): `Cap04BackgroundUploadTest.uploadedQueuesAnalysis`, `uploadedTwiceReturnsCurrentState`, `uploadedWithoutFileIsRejected`, `uploadedUpdatesLastActivity`, `Ses04AutoEndTest.activityDoesNotExtend`, `Cap05LatePhotoTest.latePhotoCanBeUploaded`
- 동시 요청: `PSes01OneOpenSessionTest` 전체, `Ses03EndSessionTest.concurrentEndsAgree`, `PCap04PhotoLimitTest.concurrentRegistrationsStopAtLimit`, `PCap03IdempotencyTest.concurrentSameKeyStoresOnePhoto`
- 시간·스케줄러(기다리는 방식이 맞는지): `Ses04AutoEndTest` 전체(특히 해석 5의 한계가 있는 `lateEndIsCappedAtSixHours`, `expiredSessionDoesNotBlockStart`), `Cap05LatePhotoTest.latePhotoReopensReviewForAutoEndedSession`
- 해석에 기댄 기대: `Cap05LatePhotoTest.latePhotoReopensReviewForDoneSession`(해석 16)
- 인증·권한: 각 클래스의 `loginRequired`, `otherUsers…IsHidden`, `Ses01StartSessionTest.otherUsersBookIsHidden`, `PCap03IdempotencyTest.keysArePerUser`, `PSes01OneOpenSessionTest.limitIsPerUser`
- 지원 코드(새로 더하거나 바꿈): `support/PhotoStorage`(SeaweedFS 컨테이너, 설정 이름, 실제 시각 맞추기, PUT), `support/PhotoStorageTest`, `support/Eventually`(다시 불러 보기), `support/AcceptanceTest`(저장소·스케줄러 설정 등록), `support/Sessions.get`(더함)
