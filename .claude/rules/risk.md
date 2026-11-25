---
paths:
  - "server/src/main/**"
  - "worker/src/**"
  - "ios/Chaekmeokja/**"
  - "ios/Packages/*/Sources/**"
---

# 위험한 곳

백엔드를 설계하거나 코드를 볼 때, 틀리면 크게 다치는 곳을 모은 기준이다. 이 앱에 한정하지 않은 일반 기준이고, 줄마다 근거 자료를 단다(맨 아래 "근거"). 서버·워커·iOS 소스를 다룰 때 읽히고, risk-reviewer는 먼저 이 파일을 연다.

- **이슈를 쓸 때**: `/issue`는 여기 걸리는 결정을 선택지와 장단점으로 보여 사람과 정하고, 이슈 Agent notes에 `(위험: <이름>)`로 적는다. 그리고 "물어볼 질문"을 Done when의 시나리오로 바꿔, 대조군과 짝으로 적는다(`tests.md` "Expectations and controls").
- **리뷰할 때**: risk-reviewer가 의심 신호에 걸린 줄마다 확인하는 테스트를 댄다. 테스트가 없는 위험이면 `/work`가 고치거나 PR 본문 Not tested에 남긴다. block 항목이면 `block`을 붙인다(`CONTRIBUTING.md` "머지").
- 이 앱에서 이미 정한 설계는 ADR(`docs/decisions/`)에 있다. 이 파일은 무엇을 의심할지만 말한다.
- 다시 날 수 있는 테스트 함정은 `tests.md`와 폴더별 테스트 rule의 "Known pitfalls"에 둔다.

## 보안

| 위험 | 무엇이 잘못되나 | 의심 신호 | 물어볼 질문 | 근거 |
| --- | --- | --- | --- | --- |
| 인증 | 토큰 발급·검증·갱신·폐기가 틀려 남이 다른 사람인 척한다 | 로그인·토큰 코드, 보안 필터 설정, 토큰 서명·만료 계산, 갱신 토큰 저장과 재사용 처리, 외부 공급자 토큰 검증 | 위조·만료된 토큰은 어느 줄에서 막나? 갱신 토큰을 다시 쓰면 무엇이 일어나나? | [1] API2, [2] V6·V7·V9 |
| 권한 | 로그인한 사용자가 남의 데이터(객체)나 쓰면 안 되는 기능(함수)에 닿는다 | 새 엔드포인트, 경로·본문으로 받은 ID로 조회하는데 "누구의 것인지" 조건이 없는 쿼리, 관리 기능과 일반 기능이 같은 경로 | 남의 ID를 넣으면 어디서 막히나(404·403)? 그 테스트가 있나? | [1] API1·API5, [2] V8 |
| 데이터노출 | 응답이나 로그·이벤트에 보여서는 안 되는 필드(개인정보, 토큰, 본문)가 나간다 | 응답 DTO에 새 필드, 엔티티를 그대로 직렬화, 로그 호출에 토큰·본문·이메일, 이벤트 payload 추가, 라이브러리 오류 로그가 SQL 값을 그대로 남김(Hibernate `org.hibernate.orm.jdbc.error`) | 이 응답의 필드는 모두 이 사용자가 봐도 되나? 로그와 이벤트에 무엇이 남나? | [1] API3, [3], [2] V14·V16 |
| 자원소모 | 요청 하나가 너무 많은 자원(목록 크기, 업로드 크기, 외부 유료 호출)을 쓰거나, 횟수 제한이 없어 비용과 장애로 번진다 | 상한 없는 `limit`·목록, 크기 제한 없는 업로드, 사용자가 반복해서 부를 수 있는 LLM 같은 유료 호출, 호출 제한(rate limit) 없음 | 한 사용자가 이걸 1분에 천 번 부르면? 한 번에 가장 크게 보낼 수 있는 값은? | [1] API4·API6 |

## 정합성·신뢰성

| 위험 | 무엇이 잘못되나 | 의심 신호 | 물어볼 질문 | 근거 |
| --- | --- | --- | --- | --- |
| 중복 | 같은 요청이 재시도·두 번 누르기로 두 번 와서 두 번 처리된다. 시간 초과가 났다고 처리가 안 된 것은 아니다 | 상태를 만드는 POST, 앱이 재시도하는 요청, 멱등 키 없이 insert, 키를 기록하는 일과 실제 변경이 다른 트랜잭션, 앱에서 두 번 누르기를 화면 상태(`.loading`, `@State`)로만 막음(시트를 닫았다 열면 풀린다) | 같은 요청이 두 번 오면 결과가 하나인가? 첫 요청이 아직 처리 중일 때 두 번째가 오면? | [4], [5], [6], [7] |
| 동시성 | 동시에 온 요청이 서로의 쓰기를 덮거나(갱신 유실), 각자는 맞지만 합치면 규칙을 깬다(쓰기 치우침) | 읽고 고쳐 쓰기, `exists`·`count`로 확인한 뒤 `save`, 유일 제약 없이 "하나만" 규칙, 낙관적 잠금(`@Version`)이나 `FOR UPDATE` 없이 수정, 같은 행들을 경로마다 다른 순서로 잠금(교착), 상태 검사와 입력 검사를 다른 시점에 읽음, 외부 응답을 기다린 뒤 id만으로 지움(그사이 같은 id로 다시 생긴 행까지) | 두 요청이 동시에 오면 무엇이 막나? 스레드 여러 개를 실제로 겹치게 한 테스트가 있나? | [8] 7장, [9] |
| 작업유실 | 비동기 작업이 사라지거나, 둘이 같은 작업을 처리하거나, 죽은 작업자가 잡은 작업이 영영 안 끝난다 | 작업 큐, `SKIP LOCKED`, 가져가기와 상태 변경이 다른 트랜잭션, 임대(lease)·시간 초과, 재시도 횟수, 실패한 작업을 모으는 곳 없음, `SKIP LOCKED`가 빈 값을 줄 때 "다른 쪽이 잡음"과 "이미 지움"을 나누지 않음 | 작업자가 작업을 잡고 죽으면? 같은 작업이 두 번 처리돼도 결과가 같나? 임대가 끝난 뒤 늦게 온 결과는 막히나? | [10], [11], [12], [8] 8장 |
| 외부호출 | DB와 외부(객체 저장소, 메시지, LLM)에 같이 쓰다 한쪽만 성공한다. 외부 응답을 그대로 믿는다 | 트랜잭션 안에서 외부 호출, DB 저장 뒤 이벤트·메시지 발행, 시간 초과·재시도 설정 없음, 계층마다 따로 재시도, 외부 응답을 검증 없이 저장, 트랜잭션 밖 외부 호출 뒤 저장이 실패해 선점 상태(`generating`)가 남음, 연결 시간 초과(`HttpConnectTimeoutException`)를 요청 시간 초과와 같이 처리, 실패해도 다음 시도 시각을 고치지 않음(재요청 폭주) | 한쪽만 성공하면 어떤 상태로 남고 누가 정리하나? 외부가 느리거나 틀린 값을 주면? | [13], [5], [1] API10 |
| 부분실패 | 여러 곳에 나눠 쓰다 중간에 실패해 일부만 남는다 | 한 유스케이스에서 여러 테이블·저장소 쓰기, 트랜잭션 경계 밖의 쓰기, 예외를 잡고 버림, 정리 호출의 예외가 원래 예외를 가림(`addSuppressed`), 묶음 처리에서 한 건의 읽기 실패가 묶음 전체를 멈춤 | 중간에 예외가 나면 무엇이 남나? 다시 시도하면 이어서 맞게 끝나나? | [8] 7장, [13] |
| 시간 | 서버 시계·시간대·여러 서버 때문에 시각 계산과 예약 작업이 틀린다 | 주입한 `Clock` 대신 `Instant.now()`·`LocalDate.now()`, 시간대 없는 날짜 계산, 예약 작업(`@Scheduled`)을 서버마다 실행, 시각 비교로 순서 정하기 | 서버가 두 대면 이 예약 작업이 두 번 도나? 사용자 시간대 자정 근처에서는? | [14], [15], [8] 8장 |

## 변경

| 위험 | 무엇이 잘못되나 | 의심 신호 | 물어볼 질문 | 근거 |
| --- | --- | --- | --- | --- |
| 스키마변경 | 되돌릴 수 없는 데이터 변경, 큰 테이블 잠금, 옛 코드가 읽는 칼럼을 바꿔 배포 중에 깨진다 | 기존 칼럼 이름·타입 변경, `NOT NULL` 추가, `DROP`, 일괄 `UPDATE`·`DELETE`, 기본값이 휘발성인 칼럼 추가. 새 테이블·새 인덱스만 만드는 것은 대개 해당하지 않는다 | 되돌릴 수 있나? 옛 코드와 새 코드가 동시에 돌아도 되나(늘리기 → 옮기기 → 줄이기)? 다른 프로그램이 읽는 칼럼인가? | [16], [17] |
| 계약 | 이미 나간 앱이 받는 API를 바꿔 앱이 깨진다 | 응답 필드 삭제·이름 변경·타입 변경, 요청에 필수 필드 추가, 기본값이나 동작의 의미 변경, 에러 코드 변경 | 지금 깔린 앱이 이 응답을 받으면 깨지나? 새 필드를 두고 옛 필드를 남길 수 있나? | [18] |

## 근거

자료마다 이 문서에서 가져온 부분을 적었다. 확인한 날: 2026-11-03.

1. [OWASP API Security Top 10 (2023)](https://api-security.owasp.org/editions/2023/en/0x11-t10): API1 객체 단위 권한, API2 인증, API3 객체 속성 단위 권한(보이면 안 되는 필드), API4 제한 없는 자원 소모, API5 함수 단위 권한, API6 업무 흐름 남용, API10 외부 API를 그대로 믿기
2. [OWASP ASVS 5.0.0 (2025-05)](https://github.com/OWASP/ASVS/tree/master/5.0/en): V6 인증, V7 세션 관리, V8 권한, V9 자체 포함 토큰, V14 데이터 보호, V16 보안 로깅과 에러 처리
3. [OWASP Logging Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html) "Data to exclude": 세션 식별값, 접근 토큰, 민감한 개인정보는 로그에 그대로 남기지 않는다
4. [AWS Builders' Library, Making retries safe with idempotent APIs](https://aws.amazon.com/builders-library/making-retries-safe-with-idempotent-APIs/): 호출자가 주는 요청 토큰으로 반복을 알아본다. 토큰 기록과 변경은 한 트랜잭션이어야 한다
5. [AWS Builders' Library, Timeouts, retries, and backoff with jitter](https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter): 시간 초과는 부작용이 없었다는 뜻이 아니다. 지터를 넣은 백오프, 계층마다 재시도하면 부하가 곱해진다
6. [Stripe, Designing robust and predictable APIs with idempotency](https://stripe.com/blog/idempotency): `Idempotency-Key` 헤더, 성공했지만 응답을 잃은 요청에는 저장한 결과를 돌려준다
7. [IETF draft, The Idempotency-Key HTTP Header Field](https://datatracker.ietf.org/doc/draft-ietf-httpapi-idempotency-key-header/): 키 재사용과 처리 중인 키에 대한 응답(422, 409). 아직 RFC가 아닌 초안이다(2026-10 개정 08)
8. Martin Kleppmann, *Designing Data-Intensive Applications* 1판(2017): 7장 트랜잭션(갱신 유실, 쓰기 치우침, 팬텀), 8장 분산 시스템의 문제(믿을 수 없는 시계, 프로세스 멈춤). 2판(2026)은 장 번호가 다르다
9. [PostgreSQL, 13.3 Explicit Locking](https://www.postgresql.org/docs/current/explicit-locking.html): `FOR UPDATE` 행 잠금은 트랜잭션이 끝날 때까지 다른 수정을 막는다
10. [PostgreSQL, SELECT "The Locking Clause"](https://www.postgresql.org/docs/current/sql-select.html): `SKIP LOCKED`는 일관되지 않은 화면을 주므로 일반 작업용이 아니고, 여러 소비자가 쓰는 큐 같은 테이블에 쓴다
11. [Amazon SQS, Visibility timeout](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-visibility-timeout.html): 처리 중 죽으면 시간이 지나 작업이 다시 보인다. 적어도 한 번 전달이라 두 번 올 수 있다. 계속 실패하는 작업은 따로 모은다(DLQ)
12. [Martin Kleppmann, How to do distributed locking (2016)](https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html): 멈췄다 깨어난 작업자는 임대가 끝난 줄 모르고 쓴다. 단조 증가하는 펜싱 토큰으로 늦은 쓰기를 막는다
13. [microservices.io, Transactional outbox](https://microservices.io/patterns/data/transactional-outbox.html): DB 변경과 메시지를 한 로컬 트랜잭션의 아웃박스 테이블에 쓰고, 따로 전달한다
14. [Java SE 21, `java.time.Clock`](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/time/Clock.html): 현재 시각이 필요한 곳에는 `Clock`을 넘기는 것이 권장이고, 시험에서 고정 시계를 쓸 수 있다
15. [ShedLock README](https://github.com/lukas-krecan/ShedLock): 여러 노드에서 예약 작업이 동시에 한 번만 돌게 하려면 바깥 저장소의 잠금이 필요하다(문제 설명의 근거로만 쓴다. 이 라이브러리를 쓰기로 정한 것은 아니다)
16. [PostgreSQL, ALTER TABLE](https://www.postgresql.org/docs/current/sql-altertable.html): 대부분 `ACCESS EXCLUSIVE` 잠금을 잡는다. 휘발성 기본값 칼럼 추가는 테이블 전체를 다시 쓴다. `SET NOT NULL`은 테이블을 훑는다
17. [Danilo Sato, Parallel Change (2014)](https://martinfowler.com/bliki/ParallelChange.html): 늘리기 → 옮기기 → 줄이기. 스키마를 바꾸는 동안 옛 스키마와 새 스키마가 함께 있게 한다
18. [Google AIP-180, Backwards compatibility](https://google.aip.dev/180): 필드 삭제·이름 변경·타입 변경, 필수 필드 추가, 기본값과 동작 의미 변경은 하위 호환을 깬다. 새 필드 추가는 괜찮다
