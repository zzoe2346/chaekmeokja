# Report: 오늘의 복습 문장과 복습 푸시

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 1분마다 살아 있는 사용자 전부를 500명씩 훑는다. 시간대로 좁히는 최적화는 미룸 (spec Decisions, 위험: 자원소모)

## Assumptions

- slice: 루트 `.env.example`의 `APNS_TEAM_ID=` 등 다섯 줄은 사람이 더한다. 작업 폴더 흐름이 고칠 수 있는 곳(`ship_check.py` 허용 목록) 밖이다. 키가 없으면 `LoggingPushSender`라 서버는 뜬다 (spec "설정")
- slice: 옛 폴더 `docs/work/2026-10-30-reminder` 지우기는 사람이 한다. 다른 작업 폴더는 허용 목록 밖이다. `docs/work/README.md`의 옛 형식 줄은 단위 5가 지운다 (spec "같이 고칠 문서")
- slice: V41의 "가짜 `Highlights`가 던짐"은 서버 형을 import하지 않는 방법(DB 값으로 한 사용자의 처리만 실패하게 하는 등)으로 바꿔 읽어도 된다. 테스트 커밋이 구현 없이 컴파일돼야 한다 (action-suggest 회고)
- slice: 테스트에서 `tick-enabled=false`는 테스트 자바 코드 쪽에서 준다. `server/src/test/resources`는 허용 목록 밖이다

## Changes

- 1: 인수 테스트 패키지는 `acceptance.reminderdailyreview`(testing.md 규칙: 폴더 이름에서 날짜와 `-`를 뺌). plan Verify의 `acceptance.reminder.*`는 `acceptance.reminderdailyreview.*`로 읽는다
- 1: V2는 문장 A와 D만으로 쓴다. B·C가 있으면 11/5에 먼저 남긴 B가 나와 "D가 먼저 나옴"과 어긋난다(테스트가 정함)
- 1: `AcceptanceTest`에 `chaekmeokja.reminder.tick-enabled=false`를 주는 `@DynamicPropertySource`를 더했다(더하기만)
- 2: `UserAccounts.reminderProfile(userId)`를 더했다(plan Shape에 없음). `TodayReviews.today(userId)`가 한 사람의 시간대를 알아야 한다
- 2: V14·V15 준비 고침: 10:00으로 옮긴 뒤 액세스 토큰이 정확히 1시간에 만료돼 401이 났다. 판정 줄은 그대로 두고 `refreshed(user)`만 더했다
- 3: plan과 달리 V25·V26·V27·V31·V32·V35·V51을 단위 3에, V36을 단위 4에 두었다. 선점·기본 본문·200이면 sent는 보내기의 뼈대라 단위 3이 만들고, 그 테스트를 뒤 층에 두면 구현 전에도 통과한다(red 검사). 단위 4는 V28·V29·V30·V36·V49·V50·V52, 단위 5는 V33·V34·V38·V39
- 3: 가짜 APNs(`FakeApns`, support)를 `AcceptanceTest`의 `@DynamicPropertySource`·`@BeforeEach`로 모든 컨텍스트에 붙였다(더하기만). 테스트 timeout은 2s
- 3: V41은 가운데 사용자의 기기 토큰에 공백을 넣어 실패를 만든다(가짜 `Highlights`는 인수 테스트 규칙상 못 쓴다)
- 3: 기기 목록은 선점 전에 읽는다(읽다 실패하면 행이 pending으로 남는다)
- 4: `Devices.remove(deviceId)`를 `remove(deviceId, pushToken)`으로 했다(spec "모듈"과 다름). 토큰이 그대로일 때만 지워, 응답을 기다리는 사이 다시 등록된 기기를 남긴다
- 4: V49의 연결 실패는 가짜 서버 전체를 닫지 않고 토큰별로 응답 없이 연결을 끊어 만든다(같은 JVM의 다른 테스트가 같은 가짜를 쓴다)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 1: 저장된 시간대를 못 읽으면 `reminderProfiles` 묶음 전체가 던져 뒤의 사용자가 빠진다 | Medium | fixed | 못 읽는 시간대는 설정의 처음 값으로 본다. 한 사람 때문에 묶음이 멈추지 않게 | 1 |
| 1: 서버 두 대면 예약 작업이 두 번 돈다 | Medium | kept | 이 층은 행 만들기뿐이고 유일 인덱스가 막는다. 보내기는 단위 4의 선점이 막는다(V25) | 1 |
| 1: 같은 사용자 동시 만들기, 시간대 바꾸기를 이 층 테스트가 보지 않는다 | Medium | kept | V7·V10·V44·V45가 `GET /library`가 있는 단위 2에 있다 | 1 |
| 1: 후보 조회와 insert 사이에 문장 행이 지워지면 FK 예외 | Low | kept | 사용자별 try가 잡고 다음 tick이 다시 만든다 | 1 |
| 1: 후보 전부를 메모리로 읽고 1분마다 사용자 수만큼 조회 | Low | kept | MVP 사용자 수에서 충분(spec Decisions 사용자 훑기) | 1 |
| 1: `ix_reviews_highlight_date`가 `lastPicked` 쿼리에 맞지 않음 | Low | kept | spec "데이터"의 인덱스 그대로. 그 쿼리는 유일 인덱스로 읽는다 | 1 |
| 1: tick 시작 시각 하나를 모든 사용자에게 쓴다 | Low | kept | 자정 경계에서만 어긋나고 다음 tick이 오늘 행을 만든다 | 1 |
| 2: 서재 한 번에 `forReview`를 두 번 부른다(reminder의 active 확인, library의 글·쪽) | Medium | kept | 결과는 같고 문장 하나라 읽기 부하만 조금 는다. `TodayReviews` 계약(spec "모듈")을 그대로 둔다 | 2 |
| 2: 책 제목이 없으면 `bookTitle`이 null로 나간다 | Low | kept | 책을 지우면 문장이 먼저 없어져 닿지 않는다(V15) | 2 |
| 2: 서재 조회 트랜잭션 안에서 오늘 행을 만든다 | Low | kept | spec "GET /library의 todayReview" 그대로. 충돌은 ON CONFLICT가 받는다(V7) | 2 |
| 2: `dismissed`로 바뀐 오늘 문장(V53)을 이 층 테스트가 보지 않는다 | Medium | kept | V53은 plan대로 단위 3에 있다. 구현(`active`)은 이 층에 있다 | 2 |
| 3: hide_preview·150자 자르기가 이 층에 없어 이 층만 나가면 본문이 실린다 | Medium | kept | 스택은 한꺼번에 머지된다. 단위 5가 한다(V33·V34) | 3 |
| 3: 선점 뒤 예외·서버 죽음이면 행이 sending에 남아 그날 푸시가 빠진다 | Medium | kept | ADR 0026이 받아들인 최대 한 번의 대가. 기기 읽기는 선점 앞으로 옮겼다 | 3 |
| 3: 기기를 하나씩 차례로 보내 느린 APNs면 tick이 길어진다 | Medium | kept | MVP 양에서 충분(하루 한 번, 사용자당 기기 1~2대). spec Deferred의 대상 좁히기와 함께 본다 | 3 |
| 3: 이 층은 실패 원인을 로그에 남기지 않는다 | Low | kept | 단위 4가 상태·reason·예외 종류를 남긴다(V36) | 3 |
| 3: 키가 비면 서명 실패로 행이 failed | Low | kept | 단위 5의 `LoggingPushSender`(V38) | 3 |
| 3: 기기 토큰 형식을 보지 않고 경로에 붙인다 | Low | kept | 호스트는 설정값 고정이고, 이상한 토큰은 그 기기만 실패한다 | 3 |
| 3: active 확인과 선점 사이에 문장이 지워지거나 알림을 끌 수 있다 | Low | kept | 창이 짧고 하루 한 번 | 3 |
| 3: `PolicyProperties` 주석 중복 | Low | fixed | 지웠다 | 3 |
| 4: 무효 기기를 id만으로 지워 그 사이 다시 등록된 행까지 지울 수 있다 | Medium | fixed | id와 토큰이 같을 때만 지운다 | 4 |
| 4: 연결 시간 초과가 요청 시간 초과와 함께 '보낸 것'으로 잡힌다 | Medium | fixed | `HttpConnectTimeoutException`을 먼저 잡아 다시 보내기로 | 4 |
| 4: 503과 410이 섞이면 남은 기기도 다시 시도하지 않고 failed | Medium | kept | spec 문자 그대로(무효 기기는 실패로 센다, "모두 확실히 안 감"만 pending). 드문 조합 | 4 |
| 4: 기기 지우기가 던지면 행이 sending에 남는다 | Low | fixed | 결과를 먼저 쓰고 기기를 지운다 | 4 |
| 4: 응답을 읽다 끊긴 IOException도 다시 보내 두 번 갈 수 있다 | Low | kept | spec이 연결 실패를 다시 보내기로 정했고 JDK가 둘을 가르지 않는다. `apns-collapse-id`가 기기에서 하나로 합친다 | 4 |

## Not tested

- 1: 같은 날 남긴 문장끼리의 `id` 순, 마지막 날짜가 같을 때의 `created_at` 순
- 1: 사용자 수가 `batch-size`의 배수일 때 한 번 더 읽는지(V42는 첫 묶음에서 멈추지 않는 것만 본다)
- 1: 서머타임 시간대의 현지 0시
- 1: V3의 `todayReview: null` 단언은 단위 2 전에는 늘 통과한다(같은 테스트의 DB 단언이 실패를 맡는다)
- 1: V6은 켠 사용자와 대조하지 않는다
- 2: `forReview`의 `active`를 `confirmed`·`deleted` 각각으로 깨 보는 테스트는 삭제 쪽(V14)만 있다
- 2: V7은 ON CONFLICT 대신 잠금으로 바꿔도 통과한다(결과가 같다)
- 2: 서재 `savedAt`을 UTC 밖 시간대 사용자로 보지 않는다
- 3: V41은 `ReminderTicker`의 사용자별 catch를 지나지 않는다(보내기가 기기 실패를 잡아 FAILED로 돌린다). catch를 지워도 통과한다
- 3: V20·V53의 대조는 같은 날이 아니라 다음 날 새 행으로 본다
- 3: 선점의 조건부 UPDATE를 일반 UPDATE로 바꿔도 V25·V26이 통과할 수 있다(시점에 기댐). V27은 sending 행을 다시 보내지 않는 것을 본다
- 3: 푸시 시각 사이에 시간대를 바꾼 경우의 정한 시각 계산
- 3: `PushMessage`·`PushTarget`·`ApnsProperties`의 toString 가림
- 4: 연결 시간 초과, 503과 410이 섞인 행, `review-push-max-attempts`를 바꾼 값
- 4: 같은 기기 ID로 다시 등록하는 동안의 지우기
- 4: V36은 JDK HttpClient·Spring 쪽 로그와 연결 실패 로그 줄을 보지 않는다
