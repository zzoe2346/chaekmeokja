# Report: 내 문장 목록·검색·상세·고치기·연관 있는 문장

plan: [plan.md](plan.md) · Stack: #122~#130

Stopped: ship: 스크립트 의심 red_check.py가 @DisplayName의 \" 이스케이프를 풀지 않음
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: 하루 AI 교정 횟수는 조건부 upsert 한 문장, 고침과 늦은 임베딩은 `text_version` 조건으로 가른다 (spec Decisions, 위험: 동시성)
- design: 완료 뒤 임베딩 작업은 Modulith 이벤트 기록(`event_publication`)으로, 이 폴더가 처음 켠다 (spec Decisions, 위험: 작업유실)
- design: 외 9개는 spec Decisions
- 4: 완료 뒤 임베딩 작업은 spec의 `ReviewCompleted` 대신 highlight 자신의 `HighlightsConfirmed`로 받는다(모듈 순환을 피하려고). 기록·다시 보내기는 같다
- ship: 검사 red가 #123(V7·V8)·#124(V16·V17)·#125(V31·V32·V35)·#130(V46)에서 FAIL "구현 전 실행이 안 됐다". 모두 `@DisplayName`에 `\"`(따옴표)가 든 테스트다. `scripts/red_check.py`의 `added_display_names`가 자바 소스 문자열을 이스케이프를 풀지 않고 그대로 이름으로 써, JUnit XML의 이름(`"`)과 맞지 않는다. `/build` 때 이 테스트들은 구현 전에 실패했다(테스트 커밋에서 직접 돌림). 판정 줄·채점 파일은 고칠 수 없어 고치지 않고 멈췄다. 스크립트가 `\"`를 풀게 고치면 다시 `/ship`할 수 있다. 다른 검사(0·1·2·3·5·6·V)는 FAIL 없음
- slice: 단위가 여덟 개다. 목록·상세·고치기·지우기(1~3, 6~7)와 임베딩·연관·AI로 고치기(4·5·8)를 두 폴더로 나눴어야 했다
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: V11 마이그레이션의 모든 표·칸·인덱스(`event_publication` 포함)를 단위 1에서 만든다 (spec "데이터"가 파일 하나로 적었다) (위험: 스키마변경)
- slice: AI로 고치기의 가짜 LLM은 서버 `TextCorrector`를 구현한 빈이 아니라 가짜 Anthropic HTTP 서버로 둔다. spec Verify 머리말의 "테스트용 `TextCorrector`"를 이렇게 읽었다 (테스트 커밋이 구현 형 없이 컴파일돼야 한다, action-suggest report Changes)
- slice: V29의 "리스너가 실패함(`JobQueue`가 예외)"은 테스트가 DB에 `embed_highlight` 넣기를 막는 트리거를 두어 만든다. `JobQueue`를 바꾼 빈은 새 메서드 때문에 구현 없이 컴파일되지 않는다
- slice: V60의 임베딩 작업은 PATCH로 만들어 단위 3에 둔다 (SQL로 넣으면 V11의 cascade만으로 구현 전에도 통과한다)
- slice: spec "같이 고칠 문서"의 옛 폴더 `docs/work/2026-10-30-highlights` 지우기는 스택 밖 PR로 둔다(다른 작업 폴더는 `/ship` 검사 3이 막는다). `work/README.md`의 옛 형식 표 줄은 스택에서 지운다
- 4: 완료 뒤 임베딩 작업은 review의 `ReviewCompleted`가 아니라 highlight가 `Highlights.confirm`(완료 트랜잭션 안)에서 내는 `HighlightsConfirmed`로 받는다. highlight가 `ReviewCompleted`를 받으면 highlight → review 의존이 생겨 순환(review → highlight)이고 V62·`ModularityTest`가 실패한다. 기록되는 이벤트·커밋 뒤·재시작 때 다시 보내기·중복 막기는 spec 그대로. V27~V30 테스트는 이 기록을 본다 (위험: 작업유실)
- 4: `@EnableAsync`를 common에 켰다. `@ApplicationModuleListener`가 커밋 뒤 따로 돌아 리스너가 실패해도 완료 응답은 200이고 실패는 기록에 남는다(V29). 이 전에는 비동기 리스너가 없었다 (위험: 작업유실)
- 8: V62의 허용 목록 "highlight → session·photo·book·job"에 user를 더해 읽는다. highlight는 로그인 사용자를 내부 ID로 바꾸려고 `UserAccounts`를 쓴다(action·review와 같다). 줄의 뜻은 방향(highlight는 action·review·library를 모른다)이다
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

## Changes
- 1: plan Verify의 단위별 필터 `acceptance.highlight.*`는 실제 패키지와 다르다. 테스트 패키지는 testing.md 규칙대로 `acceptance.highlightmysentences`이고 그 이름으로 돌렸다
- 1: book 공개에 `Books.names`(내부 ID별 공개 ID·제목, `BookName`)를 더했다. 목록 항목의 `book.id`가 필요한데 spec 모듈 표에 없다. `idsMatching`의 LIKE 이스케이프는 common `LikePattern`에 두고 highlight와 함께 쓴다
- 4: 단위 3 테스트(My05Edit*)에 준비 고침 커밋을 더했다. 완료가 이제 작업을 만들어 "PATCH 전 작업 0개"가 깨졌다. 완료가 만든 작업이 생기길 기다렸다 지우는 준비 줄만 더했다(판정 줄 그대로)
- 3: `GET /app-config`에 `highlightEditMaxLength`를 더하며 conventions.md "앱 설정" 예시도 고쳤다(spec "같이 고칠 문서", `AppConfigApiTest`가 예시와 같은지 본다)
- 1: `bookId`·`q`가 함께 오는 검색의 책 쪽은 spec의 `ANY(...)` 대신 `IN (...)`으로 붙였다(맞는 책이 없으면 없는 ID 하나). 뜻은 같다
- 6: `Highlights.countByBook`·`countBySession`은 spec대로 내부 ID를 받는다. library는 공개 ID만 가져 book·session 공개에 `Books.idsOf`·`Sessions.idsOf`(공개 ID → 내부 ID)를 더했다(plan Touches 밖: session). `GET /books`가 수를 내도록 `BookService.list`가 `ListedBook`(책 + 문장 수)을 돌려준다
- 7: V44의 "요약도 같은 규칙"은 요약 응답(`GET /sessions/{id}/summary`)에 출처 줄이 없어 해보기가 남아 있는지만 본다
- 8: Anthropic 클라이언트를 `common/config/LlmClient` 하나로 두고 action과 highlight가 제한 시간만 달리해 쓴다. `LlmProperties`를 action infra에서 `common/config`로 옮기고 `correctionModel`을 더했다. `Retry-After`는 common `RateLimitedException`을 전역 처리기가 헤더로 붙인다
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 커서가 가리킨 문장이 그 사이 사라지면 목록이 빈 쪽으로 조용히 끝남 | Medium | kept | 앱이 받은 커서를 그대로 돌려줄 때만 생기고, 처음부터 다시 부르면 된다. action 목록과 같은 방식 | highlight-list |
| 검색이 `ILIKE … OR book_id IN`이라 trigram 인덱스를 못 탈 수 있음 | Medium | kept | `user_id`로 먼저 좁히고 `limit`·`q` 100자가 있다. 사용자당 수천 건 이하(ADR 0006) | highlight-list |
| 책 이름이 없으면 항목 `book`이 null | Low | kept | 책을 지우면 문장도 cascade로 지워진다 | highlight-list |
| `processing_jobs.image_id` null 허용 뒤 워커가 `job_type`을 가리지 않으면 null을 받음 | Low | kept | 워커가 아직 없고 `embed_highlight`는 단위 3부터. spec "워커가 지킬 것"이 종류로 가른다 | highlight-list |
| `confirm` 호출 한 줄이 길다 | Low | fixed | 줄을 나눴다 | highlight-list |
| 다시 찍기로 바뀐 사진의 문장이면 상세 `photoId`가 null | Low | kept | 되짚어 보기를 마친 세션은 사진을 바꿀 수 없다(CAP-05 SESSION_CLOSED). 완료 전 바뀐 사진은 확정에서 빠진다 | highlight-detail |
| V19가 네 경우를 한 테스트에 묶어 첫 단언이 깨지면 나머지를 못 봄 | Medium | kept | 테스트 모양이다. 판정은 같고 커밋한 테스트를 고치지 않는다 | highlight-detail |
| 상세 `actions`의 `user_id` 조건을 보는 테스트가 없음 | Low | kept | 한 문장은 한 사용자 것이라 남의 해보기가 섞일 수 없다. 방어 조건으로 둔다 | highlight-detail |
| 고치기 본문 검사가 문장 조회보다 먼저라 남의 문장에 틀린 본문이면 422 | Low | kept | 문장이 있는지 알리지 않는다. spec에 순서가 없다 | highlight-edit |
| 고치기의 `FOR UPDATE`를 지워도 V38이 통과할 수 있음 | Low | kept | 잠금은 "나중 것이 남는다" 순서를 지킨다. 버전은 한 UPDATE, 작업은 `ON CONFLICT`가 막는다 | highlight-edit |
| spec은 `ReviewCompleted`를 받는다는데 구현은 `HighlightsConfirmed` | Medium | kept | 모듈 순환을 피하는 해석이다. Assumptions·Read first에 적었다. spec은 `/build`가 고치지 않는다 | highlight-embed-on-review |
| 워커가 집었거나 끝낸 뒤 이벤트를 다시 보내면 작업이 하나 더 생김 | Medium | kept | 같은 글이면 임베딩 결과가 같다. 워커는 `embedded_text_version`으로 같은 결과를 덮어쓴다 | highlight-embed-on-review |
| 기록은 부른 쪽 트랜잭션 안에서만 됨 | Medium | kept | `confirm`이 `@Transactional`이고 `JobQueue`는 MANDATORY라 트랜잭션 밖 호출은 바로 실패한다 | highlight-embed-on-review |
| `@EnableAsync`가 앱 전체에 켜짐 | Low | kept | 지금 비동기는 모듈 이벤트 리스너뿐이다 | highlight-embed-on-review |
| 리스너가 그 사이 지운 문장에도 작업을 넣음 | Low | kept | 워커의 쓰기가 `deleted_at IS NULL`로 0행이 된다(spec "워커가 지킬 것") | highlight-embed-on-review |
| 맥락 읽기가 실패하면 횟수가 롤백되고 500 | Medium | kept | LLM을 부르기 전이라 비용이 없다. spec "실패도 센다"는 LLM 실패다 | highlight-ai-correction |
| LLM 호출 실행기에 전역 동시 상한이 없음 | Medium | kept | 사용자당 하루 50번, 제한 시간 10초, 재시도 0. 해보기 제안과 같은 방식이다 | highlight-ai-correction |
| `sentenceEndIdx`만 null이면 NPE | Low | kept | 표시 문장은 시작·끝을 함께 쓴다 | highlight-ai-correction |
| `ai_correction_usage`가 users를 FK로 참조 | Low | kept | 계정 삭제는 `users` 행을 남기는 soft delete다 | highlight-ai-correction |
| 지운 문장을 PATCH로 고칠 수 있나 | Medium | kept | 이미 막혀 있다. `findTargetForUpdate`가 `deleted_at IS NULL`을 걸어 404다 | highlight-delete |
| 같은 문장을 동시에 두 번 지우기 | Low | kept | `WHERE deleted_at IS NULL` 단일 UPDATE라 먼저 쓴 시각이 남는다 | highlight-delete |
| highlight 쿼리가 `books`·`reading_sessions`를 JOIN(모듈 경계) | Medium | fixed | `Books.idsOf`·`Sessions.idsOf`로 공개 ID를 내부 ID로 바꾸고 `highlights`만 센다 | highlight-library |
| `BookHighlightCounts` 구현이 없으면 조용히 0 | Low | kept | spec "구현이 없으면 0". V59가 실제 값을 본다 | highlight-library |
| 찾기와 행 읽기 사이에 후보가 하드 삭제되면 500 | Medium | fixed | 없는 행은 거른다 | highlight-similar |
| 최소 점수를 반올림한 점수로 비교(0.495 → 0.50 들어옴) | Low | kept | spec "반올림 … 미만은 뺀다"를 반올림 값 기준으로 읽었다 | highlight-similar |
| 고침과 워커 쓰기가 실제로 겹치는 경쟁 테스트가 없음 | Low | kept | 워커가 아직 없다. 버전을 같은 UPDATE에서 올려 워커의 옛 버전 쓰기는 0행이다(V41) | highlight-edit |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- 1: 검색이 실제로 인덱스를 타는지(EXPLAIN, 큰 데이터)
- 1: `created_at`이 같은 문장끼리의 커서 경계(V6은 겹침·빠짐만 본다)
- 1: 책 제목·저자에만 맞는 문장이 dismissed·지운 상태일 때(V4는 q 없이만)
- 1: V12의 100자 q는 422가 아닌 것만 본다
- 1: 그 사이 지운 책이면 `book`이 null인 경우
- 2: 같은 `saved_at`인 해보기의 id 내림차순, `editMethod: ai`인 상세, `hl_` 접두사가 없는 ID
- 2: 남의 해보기가 `actions`에 섞이지 않는지(`user_id` 조건)
- 3: V38은 나중 PATCH가 남는지 보지 않는다
- 3: V41은 워커 코드가 아니라 테스트 SQL로 쓰기 조건을 흉내 낸다
- 3: 보충 문자(이모지)가 든 글의 길이 경계, 본문이 JSON 객체가 아닐 때의 422
- 8: 실제 `AnthropicTextCorrector`(시스템 프롬프트, 줄 구성, 모델, 응답 읽기, SDK 제한 시간). 테스트는 가짜 HTTP 서버가 받은 입력만 본다. 429 본문 모양
- 7: 남은 임베딩 작업이 그대로인지, 지운 문장에 PATCH·ai-correction이 404인지, 동시 두 번 지우기, 쪽수가 없는 지운 출처
- 6: 남의 사용자 대조군(문장 수), `recentHighlights`의 고친 글, `GET /books` 2쪽 이후와 `status` 필터의 수, book만 띄웠을 때 0
- 5: 반올림 경계(0.495), 대상의 `embedding_model`이 null, 책·쪽수가 없는 후보, 찾기와 행 읽기 사이의 삭제
- 4: 재시작 때 자동 다시 보내기 설정(테스트는 resubmit을 직접 부른다), 여러 세션을 한 번에 confirm할 때 세션별로 나뉘는 것
- 4: V28의 두 번째 처리에서 enqueue가 실제로 불렸는지(줄 완료만 본다)
- 3: 고친 뒤 옛 임베딩이 남는 것(`embedded_text_version`이 뒤처짐). 연관 찾기는 그 임베딩을 계속 쓴다
