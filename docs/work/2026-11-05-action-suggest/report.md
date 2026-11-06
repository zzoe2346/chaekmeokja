# Report: 해보기 제안·저장·목록

plan: [plan.md](plan.md) · Stack: #110~#118

Stopped: ship: PR #111 검사 red
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: finish는 상태 행 `FOR UPDATE`, `generating`이면 409, 다시 제안의 저장은 `attempt`·`generating` 조건 (spec Decisions, 위험: 동시성)
- design: LLM 응답의 근거는 번호(`S1`…)로 받고 서버가 문구 길이·근거 범위를 검사, 어긋난 제안은 버림 (spec Decisions, 위험: 외부호출)
- design: 외 5개는 spec Decisions
- slice: 단위가 여덟 개다. 제안·다시 제안·저장(1~4)과 목록·삭제·요약·서재(5~8)를 두 폴더로 나눴어야 했다
- 8: 서재 `pending`의 `type: action` 줄에는 `photoCount`·`remainingPhotoCount`가 없다(`NON_NULL`). 앱은 `type`으로 갈라 읽어야 한다
- ship FAIL #111 red: 단위 1 테스트 커밋 fb7b876만으로는 컴파일되지 않는다. `acceptance/support/FakeActionSuggester`·`ActionLlmTest`가 구현의 `action.application` 형(제안기 인터페이스)을 쓴다. 고치려면 테스트 커밋을 구현 형 없이(예: 가짜 Anthropic HTTP 서버) 다시 써야 해 이력 재작성·강제 푸시가 필요하다
- ship FAIL #118 red: V59가 구현 전에도 통과한다. Not tested에 이유를 적었지만 `V59는`처럼 한글 조사가 붙어 검사의 `\bV59\b`가 찾지 못한다(스크립트 의심: 한글이 \w라 경계가 없다)
- ship: 검사 1은 멈출 때 CI(server-test)가 아직 돌고 있었다. 검사 2·3·5·6·V는 FAIL 없음
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 표 셋과 인덱스를 단위 1의 `V10__action.sql` 하나에 모두 둔다 (spec "데이터"가 마이그레이션 하나로 적었다)
- slice: 단위 1의 선점은 `none`일 때만 가져가고, 오래된 `generating` 가져가기·저장의 `attempt` 조건·호출 상한은 단위 2에서 더한다. 그 사이 죽은 요청의 `generating`은 남는다 (같은 스택 안이다) (위험: 동시성)
- slice: 책 상세 `actionCount`(LIB-04)는 목록 단위(5)에 둔다 (V40·V52가 목록과 같은 쿼리를 본다)
- slice: V35·V47·V55는 지우기 단위(6), V54·V56은 요약 단위(7)에 둔다 (그 API가 모두 생기는 단위에 둬야 구현 전에 실패한다)
- 1: 사람이 루트 `.env.example`에 `ANTHROPIC_API_KEY=`를 더한다. 작업 폴더 흐름이 고칠 수 있는 곳 밖이다(`scripts/ship_check.py` 검사 3). 키가 없어도 서버는 뜨고 제안만 503이다(V58)
- 1: LLM 모델은 설정 `chaekmeokja.llm.action-model`의 기본 `claude-haiku-5-5`, 응답 최대 토큰 1024는 코드 상수로 둔다(정책 값이 아니라 호출 모양)
- 1: 선점을 놓친 요청이 다시 본 상태가 `none`(이긴 쪽이 그사이 실패)이면 409 `SUGGESTION_IN_PROGRESS`로 답한다. spec 상태 표에 이 경우가 없다 (위험: 동시성)
- 3: 30초 넘게 멈춘 다시 제안(`generating`인데 `proposed`가 있음)은 다음 요청(제안 받기·다시 제안)이 저장된 제안 그대로 `generated`로 되돌린다. 첫 제안 선점이 가져가 제안을 또 넣지 않게 한다. spec에 다시 제안의 멈춤이 없다 (위험: 동시성)
- 3: `keepIds`가 없거나 null이면 422 `VALIDATION_FAILED`. 본문 자체가 없거나 깨진 JSON은 전역 처리대로 400
- 4: finish 지문의 본문 해시는 `accept`를 JSON으로 다시 쓴 것의 SHA-256이다(필드 순서는 record 순서로 고정). 본문 자체가 없으면 400, `accept`가 없으면 422
- 4: 마친 뒤 다시 보낸 finish는 201이다(spec·V30). ADR 0010 7번 글은 200이라 어긋나지만 spec을 따랐다
- 5: 목록의 "같으면 `id` 내림차순"은 내부 ID로 읽었다. 커서는 (정렬 시각, 공개 ID)이고 다음 쪽은 공개 ID로 내부 ID를 찾아 비교한다
- 5: PATCH 본문이 없거나 `{}`면 422 `VALIDATION_FAILED`
- 7: V56은 spec이 "열 개 API"라 했지만 나열한 아홉 개를 확인한다
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

## Changes
- 1: 저장(markGenerated·revert)의 `attempt` 조건은 단위 2가 아니라 단위 1에 넣었다. 늦게 온 응답의 저장을 막는 같은 쿼리라 나누면 더 복잡하다. 오래된 `generating` 가져가기와 호출 상한은 단위 2 그대로
- 1: highlight 공개 record `HighlightRef`에 `bookId`를 두지 않았다. 책 제목은 해보기 행의 `book_id`로 `Books.titles`에서 얻는다
- 1: highlight → photo 의존이 생겼다. `Highlights.refs`가 근거 문장의 쪽수를 `Photos.forSessions`에서 얻는다(공개 인터페이스, 모듈 경계 테스트 통과)
- 1: 테스트 준비 두 가지를 이 층의 테스트 커밋에 넣었다(푸시 전이라 준비 고침 커밋을 따로 두지 않았다). ① 클래스패스의 Apache HttpClient가 503에 POST를 1초 뒤 다시 보내 V8·V9가 첫 응답을 못 봤다 → 새 도우미 `NoRetryApi`(JDK 클라이언트)로 제안 받기를 부른다. ② 설정이 다른 컨텍스트가 둘 늘어 테스트 DB 연결(100)이 모자랐다 → 두 테스트 바탕의 연결 풀을 작게(4·2). 처음엔 `TestcontainersConfiguration`·`AcceptanceTest`를 고쳤다가 채점 파일·있던 도우미라 되돌렸다
- 5: 공개 `Actions`를 `ActionService`가 구현한다(따로 클래스를 두지 않음). library의 `BookDetail`에 `actionCount`를 더했다
- 7: V39 준비 고침 커밋 — 열린 세션을 먼저 열어 사진 없이 끝낼 세션을 시작하지 못했다(사용자당 열린 세션 하나). 준비 순서만 바꿨다
- 8: 리스너 이름을 `ActionSessionsDeletingListener`로 했다. photo의 `SessionsDeletingListener`와 빈 이름이 겹쳐 컨텍스트가 뜨지 않았다
- 8: plan Touches의 `.env.example`은 고치지 않았다(Assumptions 1, 고칠 수 있는 곳 밖)
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 저장 트랜잭션이 실패하면 `generating`이 남아 계속 409 | Medium | fixed | 저장 실패도 내 시도면 `none`으로 되돌리고 원래 오류를 낸다 | action-suggest |
| 되돌리기 UPDATE가 실패하면 503이 500으로 바뀜 | Medium | fixed | 되돌리기 오류는 로그·suppressed로 두고 원래 응답을 지킨다 | action-suggest |
| 세션당 LLM 호출 상한이 없음 | Medium | kept | 단위 2(V16)가 더한다. 같은 스택이라 함께 머지된다 | action-suggest |
| 서버가 LLM을 기다리다 죽으면 `generating`이 풀리지 않음 | Medium | kept | 단위 2(V14) 오래된 생성 가져가기가 푼다. 같은 스택 | action-suggest |
| 늦게 온 응답이 새 시도의 제안을 덮음 | Medium | kept | 이미 `attempt`·`generating` 조건과 부분 유일 인덱스로 막는다. 겹치는 상황은 단위 2부터 생기고 V15가 확인한다 | action-suggest |
| 선점을 놓친 뒤 `none`을 보면 409 | Medium | kept | spec 표에 없는 경우. 앱은 잠시 뒤 다시 부른다(Assumptions) | action-suggest |
| `finished`면 409 `INVALID_STATE`(spec은 200 `finished`) | Low | kept | 저장 단위(4)·지우기 단위(6, V35)가 바꾼다 | action-suggest |
| 지운 문장이 근거로 계속 나옴(`refs`가 `deleted_at`을 거르지 않음) | Low | kept | 본인 데이터. "지운 문장" 표시는 spec Deferred | action-suggest |
| 로그에 본문·키가 남는지 실제 Anthropic 구현에서는 확인 안 함 | Low | kept | ID·시도·지연·예외 이름·토큰 수만 남긴다. 키는 `toString`에서 뺐다 | action-suggest |
| `MAX_TOKENS`·근거 3개가 코드 상수 | Low | kept | 호출·검증 모양이다. 근거 3개는 spec 고정 | action-suggest |
| 타임아웃 뒤 LLM 호출이 끊기는지는 SDK에 달림 | Low | kept | SDK 자체 타임아웃도 같은 값으로 둔다 | action-suggest |
| 다시 제안이 30초 넘게 멈추면 첫 제안 경로가 가져가 `proposed`를 또 넣음 | Medium | kept | 다시 제안이 아직 없어 닿지 않는다. 단위 3(다시 제안)에서 멈춘 다시 제안은 `generated`로 되돌리게 막는다 | action-stale-cap |
| 여섯 번째 호출 중 서버가 죽으면 `generating`·`llm_calls_used=6`으로 세션이 영구히 503 | Medium | kept | 상한의 뜻 그대로다(사람이 정한 R2). 세션 하나의 제안만 막힌다 | action-stale-cap |
| 상한 503 판정이 선점 UPDATE와 따로 다시 읽음 → 경계에서 409가 나갈 수 있음 | Medium | kept | 상한을 넘겨 부르는 일은 없다(UPDATE 조건이 원자적). 응답 코드만 409/503 사이로 흔들린다 | action-stale-cap |
| 선점 뒤 `attempt`를 따로 읽음 | Low | kept | 같은 트랜잭션 안이고 행 잠금이 커밋까지 남아, 다른 요청이 그사이 바꿀 수 없다 | action-stale-cap |
| 멈춘 다시 제안 풀기(`releaseStaleRegenerate`)와 그 경계를 확인하는 테스트가 없음 | Medium | kept | 테스트만 없다. 풀어도 `attempt`가 그대로라 옛 시도는 저장하지 못한다 | action-regenerate |
| 다시 제안의 늦은 응답(`markRegenerated` 0행) 테스트가 없음 | Medium | kept | 테스트만 없다. 첫 제안과 같은 `attempt`·`generating` 조건 | action-regenerate |
| 선점 0행 뒤 상한에 닿았으면 503 대신 409 | Medium | kept | 응답 코드만 다르고 LLM을 부르지 않는다 | action-regenerate |
| `keepIds` 검증(A)과 저장(B) 사이에 남긴 제안이 바뀔 수 있나 | Medium | kept | 그 사이 `generating`이라 finish·다시 제안이 409다. V33은 finish 단위가 확인 | action-regenerate |
| 본문 없는 다시 제안은 400 | Low | kept | Assumptions에 적었다 | action-regenerate |
| 남의 세션 finish → 404 테스트가 이 단위에 없음 | Medium | kept | `Sessions.reviewed`가 사용자 조건으로 찾는다. V54(요약 단위)가 확인한다 | action-finish |
| `begin` 뒤 서버가 죽으면 같은 키가 ttl 동안 409 `IDEMPOTENCY_IN_PROGRESS` | Medium | kept | review 완료와 같은 장부의 성질이다. 새 키는 `finished` 분기가 받아 데이터는 그대로 | action-finish |
| finish와 다시 제안이 겹침 | Medium | kept | 상태 행 잠금과 조건부 선점으로 막힌다(V33) | action-finish |
| `markFinished` 반환값을 보지 않음 | Low | kept | 같은 트랜잭션에서 잠근 뒤라 0행이 될 수 없다 | action-finish |
| 지문을 `accept` 크기 검사보다 먼저 만듦 | Low | kept | 해시만 계산하고 422. 본문 크기는 서버 한도 | action-finish |
| PATCH 둘이 겹치면 한쪽 변경이 덮이고, 지우기 뒤 PATCH가 `deleted_at`을 되돌릴 수 있음 | Medium | fixed | 고치기(그리고 단위 6의 지우기·되살리기)는 행을 `FOR UPDATE`로 잠가 읽는다 | action-list |
| 남의 해보기 상세·PATCH 404 테스트가 이 단위에 없음 | Medium | kept | `findSaved`가 사용자 조건으로 찾는다. V55(단위 6)가 확인한다 | action-list |
| 커서 서브쿼리에 사용자 조건이 없음 | Low | kept | 바깥 쿼리가 사용자로 거른다. 남의 ID를 넣어도 쪽 경계만 어긋나고 남의 데이터는 안 나온다 | action-list |
| `content`에 문자열이 아닌 값이면 역직렬화 실패 응답 | Low | kept | 전역 처리대로(400). spec에 없는 경계 | action-list |
| 지우기·되살리기가 `updated_at`을 바꿈 | Low | kept | 읽는 곳이 없다. 행이 바뀐 시각이라 맞다 | action-delete |
| 마친 세션 응답에도 `regenerationsLeft`가 남은 수 | Low | kept | 응답 모양을 하나로 둔다. 앱은 `status: finished`면 다시 제안 버튼을 쓰지 않는다 | action-delete |
| 지우기·되살리기·고치기가 겹치는 테스트 없음 | Low | kept | 세 경로 모두 행 잠금으로 읽는다 | action-delete |
| 문장이 있는 `reviewing` 세션의 요약 200 테스트가 없음 | Medium | kept | 상태 검사는 `open`만 409로 거른다. 같은 코드 경로를 V36(마친 세션)·V39(사진 없이 끝낸 세션)가 지난다 | action-summary |
| 요약이 여러 번 따로 읽어 동시 지우기와 어긋날 수 있음 | Low | kept | 한 트랜잭션 안의 읽기뿐이고 숫자 하나가 어긋날 뿐이다 | action-summary |
| 지운 계정의 `notificationAsked`=true 분기 테스트 없음 | Low | kept | 로그인 단계가 지운 계정을 먼저 거른다. 묻지 않는 안전한 쪽 | action-summary |
| `HighlightRepository` javadoc 순서가 엇갈림 | Low | fixed | 새 메서드를 기존 javadoc 위로 옮겼다 | action-summary |
| `pending` 후보를 `generated_at`으로 20개 자른 뒤 `endedAt`으로 합쳐, 각 20개를 넘으면 빠지는 줄이 생길 수 있음 | Medium | kept | spec Decisions "`pending` 순서"가 정한 것. action이 세션 표를 읽지 않는다 | action-library |
| `pendingTotal`(두 수의 합)과 줄(끝난 세션만)이 어긋날 수 있음 | Medium | kept | 제안은 되짚어 보기를 마친 세션에만 생겨 `reviewing`이면서 `generated`일 수 없고, 세션을 지우면 상태 행도 지운다. 정상 경로에서는 닿지 않는다 | action-library |
| 책 제목이 없으면 `bookTitle`이 null | Low | kept | 책을 지우면 세션과 상태 행도 같은 트랜잭션에서 지운다 | action-library |
| `countProposed`의 `(Long)` 형변환 | Low | kept | V50이 이 경로를 지난다 | action-library |
| 리스너 실패 때 책 삭제 롤백 테스트 없음 | Low | kept | 같은 트랜잭션의 `@EventListener`라 함께 롤백된다 | action-library |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
- 1: `SuggestionRules`의 V7 밖 경우(근거 번호 중복 `S1,S1`, `s1`·`S0` 같은 모양, LLM이 3개보다 많이 줄 때 자르기)
- 1: `AnthropicActionSuggester`(프롬프트, JSON 해석, 토큰 수만 남기는 로그). 테스트는 가짜로 바꾸고, 키 없는 경로(V58)만 실제 구현을 지난다
- 1: 저장 트랜잭션 실패와 되돌리기 실패
- 1: `Highlight.shownText()`가 `edited_text`를 고르는 것(이 단위에서 `edited_text`를 쓰는 곳이 없다)
- 1: 남의 세션으로 제안 받기 → 404(이 단위 Verify에 없다)
- 1: 어떤 예외가 503이 되는지(V9는 실패 한 가지만)
- 2: 오래된 `generating`인데 `llm_calls_used >= 6` → 503 경로
- 2: 같은 오래된 `generating`을 진짜 동시에 가져가려는 경쟁(V14는 차례로 보낸다)
- 2: 늦은 시도 1이 실패해 되돌릴 때 시도 2의 상태를 건드리지 않는지
- 2: 가져가기가 `llm_calls_used`를 올리는지(V14·V15는 LLM 호출 수만 본다)
- 3: 멈춘 다시 제안 풀기와 경계(30초 `<=`), 다시 제안의 늦은 저장
- 3: V60의 경계(호출 5에서는 다시 제안이 되는지)
- 3: 다시 제안에서 LLM 제안이 모두 검증에 버려질 때
- 3: V24는 LLM이 500ms 기다릴 때만 본다
- 4: 마친 뒤 다시 만들 때 지운 것을 빼는지, `done` 행이 들어가는지(지우기·완료는 뒤 단위)
- 4: 다른 사용자의 제안 ID로 finish
- 4: V31의 `IDEMPOTENCY_IN_PROGRESS`, V33의 finish 409 분기가 실제로 나오는지(허용만 한다)
- 5: 본문이 아예 없는 PATCH(`{}`만 본다), 변조된 커서·`done` 커서를 `todo`에 쓴 경우, 고치기 동시성
- 6: 지운 `done`을 되살린 뒤의 `done` 목록 자리, 지우기와 고치기 동시성
- 6: 테스트 작성 중 `Act04NoApiKeyTest`(V58)의 `GET /app-config`가 한 번 400이었다. 따로·다시 돌리면 통과했고 원인은 못 찾았다(흔들림)
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- 7: 문장 ID 순서와 확정 시각 순서가 어긋날 때 첫 세션 판정
- 7: 두 사용자가 모두 문장을 가질 때 `firstConfirmedSessionId`의 사용자 거르기
- 7: 지운 계정의 `notificationAsked`
- 8: V59는 구현 전에도 통과한다. library → action 의존을 단위 5(LIB-04 `actionCount`)가 이미 만들었고, 다른 방향 단언도 앞 단위 코드에서 맞다. 이 단위가 잘못된 방향을 더하면 실패한다
- 8: 각 종류가 20개를 넘고 `generated_at` 순서와 `endedAt` 순서가 다를 때의 잘림, review·action 줄이 섞여 20개를 넘을 때
- 8: `proposed`가 0개인 `generated` 세션(`suggestionCount: 0`)
