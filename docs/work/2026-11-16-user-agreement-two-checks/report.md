# Report: 가입 동의 화면을 약관·처리방침 두 체크로 줄이기

plan: [plan.md](plan.md) · Stack: #381~#385

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: 2026-11-17
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->
- slice: V15 마이그레이션의 `RENAME`·`DROP`은 `/build` "더하는 것만"과 `/ship` 검사 5에 걸린다. 사람이 `/slice` 전에 그대로 가기로 확정했다(2026-11-16). 층 2에만 두고, 검사 5에서 멈추면 사람이 "머지해"로 머지한다
- design: 요청에 남은 `ageConfirmed`, `aiProcessingVersion`은 422로 막지 않고 읽지 않는다(TestFlight 옛 빌드 호환) (spec Decisions)
- slice: 먼저 머지할 폴더 없는 PR이 머지된 판정 줄을 지운다(옛 동작을 보는 테스트). 사람이 그 PR을 보고 머지한다
- ship: `FAIL #383(agreements-columns) 5 새 마이그레이션이 있던 것을 지우거나 바꾼다(RENAME): server/src/main/resources/db/migration/V15__user_agreements_two_checks.sql`. 검사 5는 고치지 않는다. 다른 검사는 모두 통과(Verify 21/21, 층마다 구현 전 실패). 사람이 확정한 RENAME·DROP이라 사람이 "머지해"로 머지했다(2026-11-16)

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- slice: 고칠 머지된 테스트는 대부분 지워지는 동작을 본다. 먼저 머지할 폴더 없는 PR에서 그 테스트를 지우고, 생성 클라이언트 본문에는 `agreedAt`을 더한다. 새 동작은 스택의 Verify 테스트가 본다
- slice: spec이 "고칠 테스트 아님"으로 둔 `AgreementVersionChangeTest`도 먼저 PR에서 지운다. 옛 기록을 `age_confirmed_at` 칼럼에 직접 넣어, 층 2의 `RENAME` 뒤 깨진다. 같은 시나리오를 V4가 본다
- slice: 층 1의 엔티티는 `@Column(name = "age_confirmed_at")`로 옛 칼럼을 가리키고 `ai_processing_version`은 매핑하지 않는다(새 행은 null). 층 2가 칼럼 이름과 이름표를 함께 바꾼다 (위험: 스키마변경)
- 3: V18은 spec대로 `meMe()`로 쓸 수 없다(생성 `MeResponse`에 `agreements` 칸이 없음, `RawJSON.swift`). 생성 타입 `Components.Schemas.MeResponseAgreements`를 `JSONDecoder(.iso8601)`로 직접 읽는 것으로 해석했다
- 4: V19의 "거부하면 앱을 쓸 수 없습니다" 1번은 이 설계가 고친 AI 문장 "AI 처리는 앱의 핵심 기능이라, 거부하면 앱을 쓸 수 없습니다"로 센다. 같은 끝말이 Cloudflare 줄(SEO-92)에도 있어 글자 그대로면 2번이다

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->
- 3: 준비 고침. 머지된 `AgreementAPITests`의 가짜 200 응답에 `agreedAt`을 더했다. 새 스키마가 `agreedAt`을 필수로 둬 응답을 못 읽었다(먼저 PR #380에서 빠뜨림). 판정 줄은 그대로
- 4: `AppLinks.url(_:fragment:)`도 지웠다. `privacyAIURL`만 쓰던 도우미다

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 1: 계약: `GET /me` `ageConfirmedAt`→`agreedAt`, `/app-config` `aiProcessingVersion` 삭제를 옛 앱이 받음 | Medium | kept | 앱의 `MeAPI`는 자기 Decodable로 두 버전만 읽고, `AppConfig`의 AI 칸은 optional이다. 출시 전이고 TestFlight 빌드뿐이다 | 1 |
| 1: 계약: 옛 앱 POST의 `ageConfirmed`, `aiProcessingVersion` | Low | kept | Jackson 기본값이 모르는 칸을 건너뛴다. V2 대조군 둘이 본다 | 1 |
| 1: 동시성: 사용자 행 잠금 | Low | kept | `findActiveByPublicIdForUpdate` 그대로. V21이 본다 | 1 |
| 1: 스키마변경: 층 1 엔티티가 옛 칼럼 `age_confirmed_at`을 가리킴 | Low | kept | `ddl-auto: validate`는 매핑하지 않은 `ai_processing_version`(null 허용)을 문제 삼지 않는다. 층 2가 바꾼다 | 1 |
| 1: 설정: `ai-processing-version` 키 삭제 | Low | kept | `ops/`에 덮어쓰는 곳이 없고, 남아도 기동된다(V7) | 1 |
| 2: 스키마변경: 배포 중 옛 서버가 `age_confirmed_at`·`ai_processing_version`을 쓰면 500 | Medium | kept | 서버 한 대, 마이그레이션 직후 재시작이라 창이 짧다. spec Decisions가 받아들였다. 새 서버 전에 옛 서버를 내린다 | 2 |
| 2: 스키마변경: `ai_processing_version` 값은 되돌릴 수 없음 | Low | kept | 결번 기능, 사람이 확정. 되살릴 때 새 칼럼을 더한다 | 2 |
| 2: 워커·계정 삭제 쿼리가 바뀐 칼럼을 씀 | Low | kept | 워커는 쓰지 않고, 삭제 쿼리는 `user_id`만 쓴다 | 2 |
| 2: V5가 새 스키마에서 V14까지 올릴 때 `vector` 확장을 못 찾을 수 있음 | Medium | kept | 돌려서 통과했다(Auth04 14개). 확장은 `public`에 있고 search_path에 남는다 | 2 |
| 2: 테스트 도우미 `AgreementRows`가 `COALESCE(agreed_at, age_confirmed_at)`로 두 이름을 읽음 | Low | kept | 층 1·2 모두에서 통과하려는 것. 머지된 뒤 정리해도 결과가 같다 | 2 |
| 3: 계약: 새 앱이 옛 서버에 두 칸만 보내면 422 | Medium | kept | 서버 층(1·2)이 먼저 배포된다. 출시 전 | 3 |
| 3: 기기의 옛 확인 기록·`/app-config` 캐시에 `aiProcessingVersion` 키 | Medium | kept | 합성 `Codable`이 건너뛴다. AI 안내만 달랐던 사용자는 `.main`(의도). V15가 본다 | 3 |
| 3: 머지된 `AgreementAPITests` 이름에 `ageConfirmed: true`가 남음 | Low | kept | 단언은 두 버전만 본다. 테스트 이름만 낡음 | 3 |
| 4: V17이 소스 문자열을 세어 문구가 바뀌면 깨짐 | Low | kept | Verify가 정한 방식, 대조군이 있다 | 4 |

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- slice: V6(인증), V19(법 문서, 설계 브랜치에서 고침)는 spec에 `(지금도 맞음)`. 구현 전에도 통과한다
- 1: V2는 `agreedAt`을 응답과 `GET /me`로만 본다. DB에 저장된 시각은 V21만 본다
- 2: V5는 행 하나만 옮겨 본다. 여러 행·여러 사용자 이동은 보지 않는다(RENAME이라 값이 그대로 간다)
- 3: V12 `confirmAgreements`는 200 응답 본문(`agreedAt`)을 읽지 않는다. V13·V15는 가짜 API로 보고 `APIService`→`AppModel` 종단은 보지 않는다. V18은 `meMe()`가 아니라 생성 타입만 본다
- 3: V13은 구현 전에도 통과했다. 새 서버 본문에 AI 칸이 없어 옛 코드도 두 칸만 비교한다. 틀리게 바꾸면(버전 하나만 비교) 실패한다
- 4: V8, V10, V16은 구현 전에도 통과했다. 옛 네 체크 모델도 처음 꺼짐, 함께 켜고 끄기, "보기"가 체크를 안 바꿈이 같다. 두 체크만으로 시작되는 것은 V9·V11·V14가 본다
- 4: V11은 화면 모델이 넘긴 `Agreements`의 인코딩 키만 본다(실제 본문은 V12). V17은 소스 문자열만 보고 열 맞춤·큰 글자 모양은 보지 않는다(아래 화면 확인). V19는 문서 원문 문자열만 본다
- 4: 화면 확인(spec "화면 확인"): 라이트·다크·가장 큰 글자는 시뮬레이터 QA13(`docs/dev/qa/2026-11-16-simulator.md`)에서 봤다. VoiceOver 읽기는 시뮬레이터에서 볼 수 없어 보지 않았다
