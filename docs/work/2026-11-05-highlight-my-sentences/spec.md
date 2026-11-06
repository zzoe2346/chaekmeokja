# Spec: 내 문장 목록·검색·상세·고치기·연관 있는 문장

intent: [intent.md](intent.md) · previous: 옛 기획 [`2026-10-30-highlights`](../2026-10-30-highlights/spec.md)의 MY-01~05·P-MY-01·02
depends: 2026-11-05-review-look-back (`highlights` 표, `Highlights`, `ReviewCompleted`, `page_sentences`를 만든다), 2026-11-05-action-suggest (`action_sources`, `Highlights.refs`, Anthropic SDK, 해보기 상세를 만든다), 2026-11-05-photo-capture (`page_images`, `processing_jobs`, `JobQueue`, `SessionsDeleting`를 만든다)
roadmap: 7

이 폴더가 MY-01~05의 기준 문서다. 화면 규칙(4줄 자르기, 바뀐 글자 강조, 빈 상태 문구)은 옛 기획 그대로 앱 몫이다. 임베딩 모델은 [ADR 0025](../../dev/decisions/0025-embedding-voyage.md), 이벤트 기록은 [ADR 0013](../../dev/decisions/0013-review-complete-transaction.md), 작업 큐는 [ADR 0011](../../dev/decisions/0011-job-queue-lease.md)·[0012](../../dev/decisions/0012-worker-writes-db.md).

## Design

### 흐름

```
되짚어 보기 완료 ── ReviewCompleted(커밋 뒤, event_publication에 기록) ──▶ highlight: 문장마다 embed_highlight 작업
PATCH /highlights/{id} (글이 바뀜) ── 같은 트랜잭션 ──▶ text_version + 1, embed_highlight 작업
워커(이번에는 테스트가 대신): highlights.embedding·embedding_model 쓰기
GET /highlights/{id}/similar ──▶ 같은 사용자 문장 중 코사인 유사도 상위 3개
POST /highlights/{id}/ai-correction ──▶ 하루 횟수 올림 → LLM(트랜잭션 밖) → 검증 → 저장 없이 응답
```

### 대상 문장

- 내 문장 API가 다루는 것은 `review_status = 'confirmed'`이고 `deleted_at IS NULL`인 행뿐이다. 이 밖은 모두 `404 NOT_FOUND`(남의 것, 없는 것, `dismissed`, 지운 것을 가리지 않는다).
- 모든 쿼리에 `user_id` 조건을 둔다.
- `text`(응답)는 `edited_text`가 있으면 그것, 없으면 원문 `text`다.

### GET /highlights (MY-01·02)

`?bookId=&q=&cursor=&limit=` → `200`

```json
{
  "items": [
    { "id": "hl_...", "text": "질문은 답보다 오래 남는다.", "sentenceCount": 1,
      "book": { "id": "bk_...", "title": "[책 제목]" }, "page": 132, "markType": "highlighter", "savedAt": "..." }
  ],
  "nextCursor": "eyJ..."
}
```

- 순서: `created_at` 내림차순, 같으면 `id` 내림차순. `savedAt`은 `created_at`이다.
- 페이지네이션: 공통 도구(`limit` 기본 20, 1~50 밖은 `422 VALIDATION_FAILED`, 잘못된 `cursor`는 `400`).
- `bookId`: 그 책의 문장만. 남의 책·없는 책은 `404 NOT_FOUND`(book의 `Books.find`).
- `page`: 사진의 `page_number`, 없으면 `null`.
- `q`(MY-02):
  - 앞뒤 공백을 지운다. 비면 거르지 않는다. `highlight-search-max-length`(100)자를 넘으면 `422 VALIDATION_FAILED`.
  - 맞는 것: `coalesce(edited_text, text) ILIKE '%q%'` 또는 책 제목·저자에 `q`가 든 책의 문장.
  - `%`·`_`·`\`는 글자 그대로 찾도록 이스케이프한다.
  - 책 쪽은 book의 `Books.idsMatching(userId, q)`(제목·저자 부분 일치, 같은 이스케이프)로 책 ID를 받아 `book_id = ANY(...)`로 붙인다.
  - `bookId`와 함께 오면 둘 다 맞는 것만.

### GET /highlights/{highlightId} (MY-03)

목록 항목 모양에 더해:

```json
{ "originalText": "질문은 답보다 오래 남는다.", "editMethod": null, "photoId": "ph_...",
  "actions": [ { "id": "ac_...", "content": "…", "status": "todo" } ] }
```

- `originalText`: 원문 `text`. 직접 입력(`markType: "manual"`)이면 `null`.
- `editMethod`: `null`·`manual`·`ai`.
- `photoId`: 사진의 공개 ID. 원본은 `GET /photos/{photoId}/image`, 쪽수는 `PATCH /photos/{photoId}`(photo·review 그대로).
- `actions`: 이 문장이 출처인 저장한 해보기(`todo`·`done`, 지운 것 빼고), `saved_at` 내림차순. highlight가 둔 인터페이스 `HighlightActions`를 action이 구현한다(아래 "모듈").

### GET /highlights/{highlightId}/similar (MY-04, P-MY-01)

```json
{ "items": [ { "id": "hl_...", "text": "…", "bookId": "bk_...", "bookTitle": "…", "page": 171, "score": 0.83 } ] }
```

- 대상 문장이 없으면 `404`. 대상의 `embedding`이 `null`이면 `items: []`.
- 후보: 같은 사용자, 위 "대상 문장", 자기 자신 아님, `embedding`이 있고 `embedding_model`이 대상과 같음.
- `score = 1 − (embedding <=> 대상 embedding)`(코사인), 소수 둘째 자리로 반올림. `similar-min-score`(0.5) 미만은 뺀다.
- `score` 내림차순, 같으면 `id` 내림차순으로 `similar-max`(3)개.
- 벡터 인덱스 없이 정확 계산한다(ADR 0006 "사용자별 수천 건 이하").
- 쿼리는 대상 행의 `embedding`을 SQL 안에서 읽는다. 서버가 벡터 값을 자바로 다루지 않는다.

### PATCH /highlights/{highlightId} (MY-05, P-MY-02)

`{ "editedText": "…", "editMethod": "manual" | "ai" }` → `200`, 상세 모양.

- 검사(어긋나면 `422 VALIDATION_FAILED`):
  - `editedText`가 키째 없으면 422.
  - 문자열이면 앞뒤 공백을 지우고 1~`highlight-edit-max-length`(2000)자. `editMethod`는 `manual`·`ai` 중 하나여야 한다.
  - `null`이면 원문으로 되돌린다. `editMethod`는 무시한다.
- 저장:
  - `editedText`가 원문 `text`와 같으면 되돌리기와 같다(`edited_text`·`edit_method` 모두 `null`).
  - 원문 `text`는 바꾸지 않는다.
- 보이는 글(`coalesce(edited_text, text)`)이 바뀌었을 때만, 같은 트랜잭션에서:
  - `text_version = text_version + 1`(한 UPDATE 안에서 올린다)
  - job의 `JobQueue.enqueueEmbedHighlight(highlightId)`. 같은 문장에 `queued` 작업이 있으면 새로 넣지 않는다(부분 유일 인덱스 + `ON CONFLICT DO NOTHING`).
- 보이는 글이 그대로면(같은 글을 다시 보냄) `edit_method`만 바뀔 수 있고, 버전과 작업은 그대로다.
- 동시에 두 PATCH가 오면 나중 것이 남는다. 버전은 둘 다 올라가고, `queued` 작업은 하나다.

### DELETE /highlights/{highlightId} (MY-05, D17)

- `204`, `deleted_at = 지금`. 이미 지웠으면 `204`이고 `deleted_at`은 그대로다.
- 대상: 남의 것·없는 것·`dismissed`는 `404`. 지운 것은 위처럼 `204`다.
- 지운 문장은 목록·검색·상세·연관·문장 수·`recentHighlights`·해보기 입력(`Highlights.confirmedOf`)에서 빠진다.
- 남은 임베딩 작업은 그대로 둔다. 워커의 쓰기는 `deleted_at IS NULL` 조건으로 0행이 된다(아래 "워커가 지킬 것").
- **해보기 출처**: 해보기는 지우지 않는다. action이 출처를 내는 모든 응답(제안, 요약, 목록, 상세)의 출처 줄에 `deleted`를 더한다.
  - 지운 문장: `{ "highlightId": null, "text": null, "bookTitle": "…", "page": 132, "deleted": true }`
  - 그 밖: 지금 모양 + `"deleted": false`
  - `Highlights.refs`가 지운 문장도 `deleted: true`로 돌려준다(지금은 빼거나 모른다).

### POST /highlights/{highlightId}/ai-correction (MY-05, P-MY-02·03·04)

본문 없음 → `200 { "suggestedText": "…", "changed": true, "promptVersion": "fix-v1" }`. 저장하지 않는다.

1. 대상 문장 확인. 없으면 `404`이고 횟수를 세지 않는다.
2. **하루 횟수**(R1): `ai_correction_usage`에 `(user_id, 오늘 UTC 날짜)` 줄을 한 문장으로 올린다.
   - `INSERT … ON CONFLICT DO UPDATE SET count = count + 1 WHERE count < 한도 RETURNING count`
   - 0행이면 `429 RATE_LIMITED`, `Retry-After`는 다음 UTC 자정까지의 초. LLM을 부르지 않는다.
   - 한도는 `ai-correction-daily-limit`(50). 실패한 호출도 센다(P-MY-03).
3. **맥락**(R2):
   - 같은 사진의 페이지 문장 중 `sentence_start_idx − 2` ~ `sentence_end_idx + 2`(`ai-correction-context-sentences`)를 받는다. 범위 밖은 자르고, 그 문장 자신(`start`~`end`)은 맥락에서 뺀다(보이는 글로 따로 간다).
   - highlight가 둔 인터페이스 `HighlightContexts`를 review가 구현한다.
   - 직접 입력이면 맥락이 없다.
4. **LLM**: 트랜잭션 밖에서 `TextCorrector`를 부른다.
   - 제한 시간 `ai-correction-timeout`(10초), SDK 재시도 0.
   - 보내는 것: 지금 보이는 글과 맥락 문장 글만. 사용자 ID·이메일·책 제목은 보내지 않는다.
5. **검증**(P-MY-04):
   - 응답 글의 앞뒤 공백을 지운다.
   - 비었거나, 길이 차이가 `max(5, 지금 글 길이 × ai-correction-max-change-ratio(0.2))`자를 넘으면 버린다. `changed: false`, `suggestedText` = 지금 글이다.
   - 지금 글과 같아도 `changed: false`다.
6. 시간 초과·예외·키 없음은 `503 AI_CORRECTION_UNAVAILABLE`이다. 문장은 그대로다.

- 로그에는 문장 ID, 성공 여부, 지연, 토큰 수만 남긴다. 글은 남기지 않는다.

### 임베딩 작업 (MY-04, D11)

- highlight가 `ReviewCompleted`를 `@ApplicationModuleListener`로 받는다(커밋 뒤, 기록되는 이벤트, ADR 0013). 이벤트의 `highlightIds`마다 `JobQueue.enqueueEmbedHighlight`를 부른다.
  - `confirmed`가 아닌 ID는 건너뛴다.
  - 같은 이벤트가 다시 와도 `queued` 작업은 문장마다 하나다(위 중복 막기).
- 이 폴더가 Modulith 이벤트 기록을 처음 켠다. `spring-modulith-starter-jdbc`를 더하고 `event_publication` 표를 Flyway로 만든다.
  - 스키마는 쓰는 Modulith 버전의 PostgreSQL 스키마 그대로 옮긴다.
  - `spring.modulith.events.jdbc.schema-initialization.enabled: false`
  - `spring.modulith.events.republish-outstanding-events-on-restart: true`. 다시 보내도 중복 막기가 있어 같다.
- job: `JobQueue.enqueueEmbedHighlight(highlightId)`를 더한다(`queued`, `attempts = 0`, `run_after = 지금`).

### 워커가 지킬 것 (워커 로드맵, 이번에 구현하지 않음)

- `embed_highlight` 작업을 ADR 0011대로 가져가고, `coalesce(edited_text, text)`와 `text_version`을 읽는다.
- Voyage로 임베딩을 만든다(ADR 0025, 문장 글만 보냄).
- 한 트랜잭션에서:
  - `UPDATE highlights SET embedding, embedding_model = 'voyage-3.5-lite', embedded_text_version = <읽은 버전> WHERE id = ? AND text_version = <읽은 버전> AND deleted_at IS NULL`
  - 작업 완료(시도 번호 조건, ADR 0011·0012). 위 UPDATE가 0행이어도 작업은 `done`이다. 새 글이면 새 작업이 이미 있다.

### 서재와 책에 채우는 것 (LIB-01·04)

- `GET /library` `recentHighlights`: `[{ "id", "text" }]`, 최근 순 `library-recent-highlights-limit`(5)개. library가 `Highlights.recent(userId, limit)`를 부른다.
- 서재 `readingBooks[].highlightCount`, 책 상세 `highlightCount`, 책 상세 `sessions[].highlightCount`: library가 `Highlights.countByBook(userId, bookIds)`·`countBySession(userId, sessionIds)`를 부른다.
- `GET /books` 항목의 `highlightCount`: book이 인터페이스 `BookHighlightCounts`를 두고 highlight가 구현한다. 구현이 없으면(book만 띄운 테스트) 0이다.
- 세는 것은 위 "대상 문장"뿐이다(`dismissed`·지운 것 빼고).

### 데이터

새 마이그레이션 `V11__highlight.sql` (action의 `V10` 다음).

- `CREATE EXTENSION IF NOT EXISTS pg_trgm`.
- `highlights`에 더한다:

| 칸 | 뜻 |
| --- | --- |
| `book_id` | FK `books` `ON DELETE CASCADE`. 세션의 책. 더한 뒤 `reading_sessions`로 채우고 `NOT NULL` |
| `text_version` | `int NOT NULL DEFAULT 1`. 보이는 글이 바뀔 때마다 +1 |
| `embedding` | `vector(1024)`, null 가능(ADR 0025) |
| `embedding_model` | null 가능 |
| `embedded_text_version` | null 가능. 임베딩이 어느 글로 만들어졌나 |

  - 인덱스:
    - 목록: `(user_id, created_at desc, id desc) WHERE review_status = 'confirmed' AND deleted_at IS NULL`
    - 책: `(book_id)`
    - 검색: GIN `(coalesce(edited_text, text) gin_trgm_ops)`
  - `Highlights.confirm`은 session의 `Sessions.bookIdOf(sessionId)`로 `book_id`를 채운다(review의 호출 모양은 그대로).
- `processing_jobs`:
  - `highlight_id` FK `highlights` `ON DELETE CASCADE`를 더한다.
  - `image_id`의 `NOT NULL`을 푼다.
  - CHECK: `analyze_photo`면 `image_id`만, `embed_highlight`면 `highlight_id`만 있다.
  - 부분 유일 인덱스 `(highlight_id) WHERE job_type = 'embed_highlight' AND status = 'queued'`.
- `ai_correction_usage` (highlight): PK `(user_id, usage_date)`, `user_id` FK `users`, `count int`, `updated_at`.
- `event_publication`: Modulith 스키마.

### 설정

| 키 | 기본 | 앱에 | 뜻 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.highlight-search-max-length` | 100 | 아니오 | `q` 길이 |
| `chaekmeokja.policies.highlight-edit-max-length` | 2000 | 예(`highlightEditMaxLength`) | 고친 글 길이 |
| `chaekmeokja.policies.similar-max` | 3 | 아니오 | P-MY-01 |
| `chaekmeokja.policies.similar-min-score` | 0.5 | 아니오 | P-MY-01, 실제 데이터로 조정 |
| `chaekmeokja.policies.ai-correction-daily-limit` | 50 | 아니오 | P-MY-03 |
| `chaekmeokja.policies.ai-correction-context-sentences` | 2 | 아니오 | 앞뒤 맥락 문장 수 |
| `chaekmeokja.policies.ai-correction-max-change-ratio` | 0.2 | 아니오 | P-MY-04 |
| `chaekmeokja.policies.ai-correction-timeout` | `10s` | 아니오 | MY-05 |
| `chaekmeokja.policies.library-recent-highlights-limit` | 5 | 아니오 | `recentHighlights` 수 |
| `chaekmeokja.llm.correction-model` | `claude-haiku-5-5` | 아니오 | AI로 고치기 모델 |

### 정책 (옛 기획에서 옮기고 더함)

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-MY-01 | 연관 있는 문장 | 코사인 유사도 상위 3개, 0.5 미만은 뺀다 | 억지로 채우지 않는다. 기준은 실제 데이터로 정한다 |
| P-MY-02 | 글자 고치기 | (확정, 2026-10-30) 자동 교정은 하지 않는다. 누를 때만 AI 교정, 미리 보고 적용. 문장 상세에서만 | 비용은 누를 때만, 뜻이 바뀌어도 사용자가 고른다 |
| P-MY-03 | AI 교정 횟수 | 사용자당 하루(UTC) 50번, 실패도 센다 | 문장마다 누를 수 있어 문장 단위 상한으로는 비용이 막히지 않는다(R1) |
| P-MY-04 | AI 교정 결과 버리기 | 길이 차이가 `max(5자, 20%)`를 넘으면 버린다 | 뜻이 바뀌는 고침을 막는다 |

### 모듈

- `highlight`:
  - 표: `highlights`(칸 더함), `ai_correction_usage`
  - API: 위 여섯 개, `ReviewCompleted` 리스너
  - 공개: `Highlights.recent`·`countByBook`·`countBySession`, `Highlights.refs`에 `deleted`
  - 인터페이스: `HighlightActions`(action이 구현), `HighlightContexts`(review가 구현), `TextCorrector`(application)와 Anthropic 구현(infra)
  - book의 `BookHighlightCounts`를 구현한다
- `action`: `HighlightActions` 구현(`forHighlight(userId, highlightId)`), 출처 줄의 `deleted`.
- `review`: `HighlightContexts` 구현(`around(imageId, start, end, n)`).
- `book`: `BookHighlightCounts` 인터페이스, `Books.idsMatching(userId, q)`.
- `session`: `Sessions.bookIdOf(sessionId)`.
- `job`: `enqueueEmbedHighlight`, `processing_jobs` 칸.
- `library`: `recentHighlights`, `highlightCount` 세 곳.
- `common`: Anthropic 클라이언트 빈을 action infra에서 `common/config`로 옮긴다. action과 highlight가 함께 쓰고, 키 설정(`chaekmeokja.llm.api-key`)은 그대로다.
- 의존: highlight → session·photo·book·job, action·review·library → highlight. highlight는 action·review·library를 모른다(ADR 0008 검사).

### 같이 고칠 문서

- `common/data-model.md`:
  - `HIGHLIGHTS`에 `book_id`·`text_version`·`embedding vector(1024)`·`embedding_model`·`embedded_text_version`
  - `PROCESSING_JOBS`의 `highlight_id`, `image_id` null 가능
  - `AI_CORRECTION_USAGE`, `EVENT_PUBLICATION`을 새로
- `common/conventions.md`:
  - API 표의 문장 줄을 이 폴더로
  - `policies`에 `highlightEditMaxLength`
  - 요청 제한 줄의 AI 교정은 P-MY-03을 가리키기
- `common/screens.md`: S12·S13의 동작 기준과 시안 지도의 `work/2026-10-30-highlights`를 이 폴더로.
- `dev/roadmap.md`: 워커 목록에 "`embed_highlight` 작업(이 폴더 '워커가 지킬 것')".
- `work/README.md`: 옛 형식 표에서 `2026-10-30-highlights` 줄을 지우고 옛 폴더도 지운다.

### 이미 나간 앱

- 나간 앱이 없다.
- 해보기 출처 줄에 `deleted`를 더하고, 지운 문장이면 `highlightId`·`text`가 `null`이 된다. 새 칸 추가와 null 값이라 깨지는 것이 없다.
- `highlightCount`·`recentHighlights`는 칸이 이미 있고 값만 채운다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | MY-01~05, MY-04는 서버 쪽(작업 등록, 찾기), `recentHighlights`·`highlightCount`, 해보기의 "지운 문장" | 사람이 정함(Q2·Q4) |
| [위험: 외부호출] 임베딩 모델 | ADR 0025대로 Voyage `voyage-3.5-lite`, 1024차원, 워커가 부름 | OpenAI, `bge-m3` 자체 실행. 사람이 정함(Q1) (위험: 외부호출) |
| AI로 고치기 LLM | action과 같은 Anthropic SDK, `claude-haiku-5-5`, `TextCorrector`로 감쌈 | 사람이 정함(Q3). 새 업체를 늘리지 않는다 |
| [위험: 자원소모] AI 교정 횟수 | 사용자당 하루 50번, 실패도 셈, 넘으면 429 | 문장당 5번은 문장 수만큼 늘어 상한이 없다. 두지 않기는 공통 제한 전까지 비용이 끝없다. 사람이 정함(R1) (위험: 자원소모) |
| [위험: 데이터노출] AI 교정에 보내는 글 | 지금 글 + 같은 사진 앞뒤 2문장. ID·이메일·책 제목은 안 보냄 | 그 문장만 보내면 끊긴 낱말을 문맥 없이 고친다. 사람이 정함(R2) (위험: 데이터노출) |
| [위험: 동시성] 하루 횟수 세기 | 조건부 upsert 한 문장(`WHERE count < 한도 RETURNING`) | 읽고 비교한 뒤 쓰기는 동시에 오면 한도를 넘는다 (위험: 동시성, 묻지 않음) |
| [위험: 동시성] 고침과 늦은 임베딩 | `text_version`을 두고 워커는 읽은 버전이 그대로일 때만 쓴다 | 버전 없이 쓰면 옛 글의 늦은 결과가 새 글의 임베딩을 덮는다 (위험: 동시성, 묻지 않음) |
| [위험: 중복] 임베딩 작업 | 문장마다 `queued` 하나(부분 유일 인덱스 + `ON CONFLICT DO NOTHING`) | 고칠 때마다·이벤트를 다시 보낼 때마다 작업이 쌓이면 Voyage 호출이 그만큼 는다 (위험: 중복, 묻지 않음) |
| [위험: 작업유실] 완료 뒤 작업 등록 | ADR 0013대로 기록되는 이벤트(`event_publication`), 재시작 때 다시 보냄 | review 트랜잭션에서 직접 넣기는 review가 임베딩을 알게 된다(ADR 0013 대안) (위험: 작업유실, 묻지 않음) |
| [위험: 외부호출] 트랜잭션과 LLM | 횟수 올림은 짧은 트랜잭션, LLM은 밖, SDK 재시도 0, 결과 길이 검증 | 트랜잭션 안에서 부르면 연결을 10초 잡는다. 응답을 그대로 믿으면 뜻이 바뀐 글이 "적용" 한 번에 들어간다 (위험: 외부호출, 묻지 않음) |
| [위험: 권한] 문장 접근 | 모든 쿼리에 `user_id`, 연관 후보도 같은 사용자만, 남의 것은 404 | 403은 있다는 사실을 알린다 (위험: 권한, 묻지 않음) |
| [위험: 자원소모] 검색 | `q` 100자, `limit` 50, trgm GIN 인덱스, LIKE 이스케이프 | 길이 제한 없는 `%q%`는 인덱스 없이 표를 훑는다 (위험: 자원소모, 묻지 않음) |
| [위험: 스키마변경] `highlights.book_id` | 칸을 null로 더하고 채운 뒤 `NOT NULL`. `processing_jobs.image_id`는 `NOT NULL`만 푼다 | 나간 앱·운영 데이터가 없고 표가 작다. 푸는 쪽은 옛 코드를 깨지 않는다 (위험: 스키마변경, 묻지 않음) |
| [위험: 데이터노출] 로그 | 문장 글·교정 결과는 남기지 않음 | 루트 CLAUDE.md (위험: 데이터노출, 묻지 않음) |
| 모듈 순환 피하기 | 상세의 해보기, 교정 맥락, `GET /books`의 문장 수는 받는 쪽이 인터페이스를 두고 다른 모듈이 구현 | action·review가 이미 highlight를 부르므로 거꾸로 부르면 순환이다(ADR 0008) |
| `book_id` 칸 | highlights에 둔다 | 세션 표를 조인하면 모듈 경계를 넘는다. action의 `action_items.book_id`와 같다 |
| 책 제목 검색 | book이 맞는 책 ID를 주고 highlight가 `ANY`로 붙임 | 책 표 조인은 경계를 넘는다. 사용자당 책 수가 작다 |
| 연관 계산 | 정확 계산, 인덱스 없음, 같은 `embedding_model`끼리만 | ADR 0006. 모델을 바꾸는 중에 다른 모델의 점수가 섞이지 않게 |
| 임베딩 없는 문장 | 대상이면 `[]`, 후보에서는 뺌 | 워커 전까지 늘 `[]`다. 앱은 영역을 숨긴다 |
| 원문과 같은 글로 고침 | 되돌리기와 같음 | 원문과 같은 `edited_text`는 수정률을 부풀린다 |
| 지운 문장 다시 DELETE | `204`, `deleted_at` 그대로 | 앱 재시도가 실패로 보이지 않게 |
| 지운 문장의 해보기 출처 | `highlightId`·`text`는 null, 책·쪽수는 남김, `deleted: true` | 지운 글을 보여 주지 않는다. ID를 주면 앱이 404 상세로 간다 |
| 하루의 경계 | UTC 날짜 | 비용 상한이 목적이라 사용자 시간대가 필요 없다(루트 CLAUDE.md "시간") |
| Anthropic 클라이언트 | `common/config` 빈 하나를 action·highlight가 씀 | 모듈마다 만들면 키·시간 초과 설정이 두 벌이다 |
| 이벤트 다시 보내기 | 재시작 때 다시 보냄 켬 | 받는 쪽이 중복을 막으니 다시 보내도 같다 |

- Dependencies: `org.springframework.modulith:spring-modulith-starter-jdbc` (`ReviewCompleted` 기록과 다시 보내기, ADR 0013. 이미 쓰는 Modulith BOM이 버전을 관리한다. 비교: 직접 만든 아웃박스 표)

## Verify

모두 HTTP 입구와 DB로 확인한다. 문장은 review의 도우미(또는 `highlights` 행 직접 넣기)로 만든다. 임베딩은 테스트가 `UPDATE highlights SET embedding = '[…]'::vector`로 넣는다. 점수를 정하려고 몇 칸만 쓴 1024차원 벡터를 쓴다. LLM은 테스트용 `TextCorrector`가 대신한다. 정한 답을 주거나, 기다리거나, 실패하고, 받은 입력을 기록한다. 시각은 테스트 시계로 움직인다.

- 목록 (MY-01)
  - V1 (MY-01) 문장 3개를 다른 시각에 남김 → 200, 최근 순, 항목 칸 `id`(`hl_`)·`text`·`sentenceCount`·`book.id`·`book.title`·`page`·`markType`·`savedAt`
  - V2 (MY-01) 고친 문장 → `text`가 고친 글
  - V3 (MY-01) `bookId`=A책 → A책 문장만 / 남의 책 ID → 404 `NOT_FOUND` / 없는 책 ID → 404
  - V4 (MY-01) `confirmed` 1개, `dismissed` 1개, 지운 문장 1개 → 목록에 `confirmed` 1개만
  - V5 (위험: 권한) 사용자 A 문장 2개, B 문장 1개 → A의 목록 2개, B의 문장 없음
  - V6 (MY-01) 문장 45개 `limit=20` → 20·20·5, 마지막 `nextCursor: null`, 겹침·빠짐 없음 / `limit=50` → 45개 / `limit=51`·`limit=0` → 422 `VALIDATION_FAILED` / 잘못된 `cursor` → 400
  - V7 (MY-01) 쪽수 없는 사진의 문장 → `page: null` / 직접 입력 → `markType: "manual"`
- 검색 (MY-02)
  - V8 (MY-02) `q=기억` → 본문에 "기억"이 든 문장만 / 아무 데도 없는 낱말 → 200 `items: []`
  - V9 (MY-02) 고친 글에만 있는 낱말 → 찾음 / 원문에만 있고 고친 글에는 없는 낱말 → 못 찾음
  - V10 (MY-02) 책 제목 일부 → 그 책 문장 모두 / 저자 일부 → 그 책 문장 모두 / 본문·제목·저자 어디에도 없는 낱말 → `[]`
  - V11 (위험: 자원소모) `q=%` → `%`가 든 문장만(없으면 `[]`), `q=_`도 같다. 대조: `q` 없음 → 모두
  - V12 (MY-02) `q` 101자 → 422 / 100자 → 200 / 공백만 → 거르지 않은 목록
  - V13 (MY-02) `q`와 `bookId`를 함께 → 둘 다 맞는 문장만
  - V14 (위험: 권한) B 책 제목으로 A가 검색 → B의 문장이 나오지 않음
- 상세 (MY-03)
  - V15 (MY-03) 고치지 않은 문장 → `originalText` = 원문, `editMethod: null`, `photoId`(`ph_`), `actions: []`
  - V16 (MY-03) 직접 고친 문장 → `text` = 고친 글, `originalText` = 원문, `editMethod: "manual"`
  - V17 (MY-03) 직접 입력 문장 → `markType: "manual"`, `originalText: null`
  - V18 (MY-03) 이 문장이 출처인 해보기 `todo` 1·`done` 1·`proposed` 1·`dismissed` 1·지운 것 1 → `actions`에 `todo`·`done` 둘만, `saved_at` 내림차순
  - V19 (위험: 권한) 남의 문장 → 404 / 지운 문장 → 404 / `dismissed` → 404 / 없는 ID → 404. 대조: 내 문장 → 200
- 연관 있는 문장 (MY-04, P-MY-01)
  - V20 (MY-04) 대상과 점수 0.9·0.8·0.7·0.6·0.3인 내 문장(0.8은 다른 책) → 0.9·0.8·0.7 순 3개, 각 `score`·`bookId`·`bookTitle`·`page`
  - V64 (MY-04) 코사인 0.8349인 후보 → `score: 0.83` / 점수가 같은 두 후보 → `id` 내림차순
  - V21 (P-MY-01) 후보가 0.49와 0.3뿐 → `items: []` / 0.5인 후보 → 그 하나
  - V22 (MY-04) 대상의 임베딩이 없음 → 200 `items: []`
  - V23 (위험: 권한) 점수 0.95인 남의 문장, 지운 문장, `dismissed` 문장과 0.6인 내 문장 → 내 문장 하나만
  - V24 (MY-04) 결과에 대상 자신이 없다
  - V25 (위험: 권한) 남의 문장의 `similar` → 404
  - V26 (MY-04) 점수 0.9지만 `embedding_model`이 다른 문장 → 빠짐. 대조: 같은 모델 0.7 → 나옴
- 임베딩 작업 (MY-04)
  - V27 (MY-04) 되짚어 보기 완료(`confirmed` 3, `dismissed` 2) → 커밋 뒤 `embed_highlight` `queued` 작업 3개, 각 `highlight_id`가 `confirmed` 문장, `image_id` null
  - V28 (위험: 중복) 같은 `ReviewCompleted`를 다시 보냄 → 작업은 문장마다 1개 그대로
  - V29 (위험: 작업유실) 리스너가 실패함(`JobQueue`가 예외) → `event_publication`에 끝나지 않은 줄이 남음, 작업 0개 / 다시 보내기 → 작업 3개, 줄 완료
  - V30 (위험: 작업유실) 완료가 409 `REVIEW_NOT_READY`로 끝남 → 작업 0개, `event_publication` 줄 없음
- 고치기 (MY-05)
  - V31 (MY-05) `{editedText, editMethod: "manual"}` → 200 상세 모양, `edited_text` 저장, `edit_method = manual`, 원문 `text` 그대로, `text_version` 1→2, `embed_highlight` `queued` 1개
  - V32 (MY-05) `editMethod: "ai"` → `edit_method = ai`
  - V33 (MY-05) 고친 문장에 `editedText: null` → `edited_text`·`edit_method` null, `text_version` +1, 작업 등록
  - V34 (MY-05) 원문과 같은 글 → `edited_text` null(되돌리기와 같음)
  - V35 (위험: 중복) `manual`로 고친 문장에 같은 글을 `editMethod: "ai"`로 보냄 → 200, `edit_method = ai`, `text_version` 그대로, 새 작업 없음
  - V36 (MY-05) `editedText` 빈 문자열·공백만·2001자, 키 없음, `editMethod` 없음, `editMethod: "auto"` → 모두 422 `VALIDATION_FAILED`, 글 그대로 / 2000자 → 200 / `"  글  "` → 200, `edited_text = "글"` / 앞뒤 공백을 붙인 2000자 → 200
  - V37 (위험: 중복) `queued` 작업이 있는 채로 두 번 더 고침 → `queued` 작업 1개, `text_version` 3
  - V38 (위험: 동시성) 다른 글로 PATCH 두 개를 동시에 → 둘 다 200, `text_version` = 처음 + 2, `queued` 작업 1개, `edited_text`는 두 글 중 하나
  - V39 (위험: 권한) 남의 문장 PATCH → 404, 그 문장 글 그대로 / 지운 문장·`dismissed` 문장 PATCH → 404
  - V40 (MY-05) 고친 뒤 목록·검색이 고친 글로 보이고 찾아진다
  - V41 (위험: 동시성) 워커 흉내: 버전 1로 읽은 뒤 고침(버전 2), 버전 1 조건으로 임베딩 쓰기 → 0행, 임베딩 없음. 대조: 버전 2 조건 → 1행 / 지운 문장에 지금 버전 조건으로 쓰기 → 0행, 임베딩 없음. 대조: 안 지운 문장 → 1행
- 지우기 (MY-05, D17)
  - V42 (MY-05) DELETE → 204, 목록·검색·상세(404)·다른 문장의 `similar`·`highlightCount`·`recentHighlights`에서 빠짐 / 다시 DELETE → 204, `deleted_at` 그대로
  - V43 (위험: 권한) 남의 문장 DELETE → 404, 그 문장 `deleted_at` null 그대로 / `dismissed` 문장 DELETE → 404, `deleted_at` null / 없는 ID → 404
  - V44 (MY-05) 출처 2개(hl1·hl2)인 해보기에서 hl1을 지움 → 해보기 상세·목록에 그대로 있고, 출처 hl1 줄은 `deleted: true`·`highlightId: null`·`text: null`·`bookTitle`·`page` 있음, hl2 줄은 `deleted: false`와 글 그대로. 제안 응답(`POST …/action-suggestions`)과 요약(`GET /sessions/{id}/summary`)의 출처 줄도 같은 규칙
  - V45 (MY-05) 지운 문장은 다시 제안의 LLM 입력에 없다. 대조: 지우지 않은 문장은 있다
- AI로 고치기 (MY-05, P-MY-02·03·04)
  - V46 (MY-05) 교정기가 고친 글을 줌 → 200 `changed: true`, `suggestedText`, `promptVersion: "fix-v1"`, DB 글·`text_version` 그대로
  - V47 (MY-05) 교정기가 지금 글과 같은 글을 줌 → `changed: false`, `suggestedText` = 지금 글
  - V48 (P-MY-04) 20자 문장에 30자 결과 → `changed: false`, `suggestedText` = 지금 글 / 대조: 23자 결과 → `changed: true`
  - V49 (위험: 데이터노출) 교정기가 받은 입력:
    - `idx` 5인 문장 → 고친 글이 있으면 그것과 `idx` 3·4·6·7 문장 글
    - `idx` 0 → 1·2만
    - `idx` 5~6 두 문장 → 맥락은 3·4·7·8, 5·6은 보이는 글에만 있다
    - 직접 입력 → 맥락 없음
    - 어느 입력에도 사용자 ID·이메일·책 제목이 없다
  - V50 (MY-05) 교정기가 11초 기다림 / 예외 → 503 `AI_CORRECTION_UNAVAILABLE`, 문장 그대로
  - V51 (MY-05) API 키가 빈 설정으로 띄움 → 서버가 뜨고, `ai-correction` → 503 `AI_CORRECTION_UNAVAILABLE`
  - V52 (위험: 자원소모) 하루 50번째 → 200, 51번째 → 429 `RATE_LIMITED`와 `Retry-After`(다음 UTC 자정까지 초), 교정기 호출 50번 / 시계가 23:00:00Z일 때 51번째 → `Retry-After: 3600` / 시계를 다음 UTC 날로 → 200
  - V53 (P-MY-03) 교정기가 50번 실패(503) → 51번째 429
  - V54 (위험: 동시성) 49번 쓴 뒤 동시에 5번 → 200 하나, 429 넷, 줄의 `count` 50, 교정기 호출 50번
  - V55 (위험: 자원소모) A가 50번 쓴 뒤 B → 200. 대조: A → 429
  - V56 (위험: 권한) 남의 문장·지운 문장·`dismissed` 문장 → 404, 교정기 호출 0, 횟수 그대로
  - V57 (위험: 데이터노출) 고치기·AI로 고치기 중 남은 로그에 문장 글·교정 결과 글이 없다
- 서재와 책 (LIB-01·04)
  - V58 (LIB-01) 문장 7개(하나는 지움, 하나는 `dismissed`) → `recentHighlights`가 남은 것 중 최근 5개 `{ id, text }`
  - V59 (LIB-04) A책 `confirmed` 3(그중 1개 지움)·`dismissed` 1, B책 0 → `GET /books`·서재 `readingBooks`·책 상세의 A `highlightCount` 2, B 0, 책 상세 세션 줄도 세션별로 같은 규칙
  - V60 (LIB-05) A책을 지움 → A책 문장과 그 임베딩 작업이 사라지고, B책 문장과 작업은 남는다
  - V61 `GET /app-config`의 `highlightEditMaxLength`가 설정과 같다
- 모듈
  - V62 모듈 경계: highlight → session·photo·book·job, action·review·library → highlight 방향만. highlight는 action·review·library를 모른다(ADR 0008 검사)
  - V63 로그인 필요: 여섯 API 모두 토큰이 없으면 401 `UNAUTHORIZED`

## Deferred

- 워커의 `embed_highlight` 처리와 Voyage 호출(위 "워커가 지킬 것"): 워커 로드맵. 그때 ADR 0025의 한국어 문장 짝 확인도 한다
- `similar-min-score`(0.5)를 실제 데이터로 조정하기: 임베딩이 쌓인 뒤
- 오늘의 복습 문장을 지웠을 때 그날은 복습 없음(P-RVW-03): reminder 폴더
- 지운 문장을 DB에서 완전히 지우기, `ai_correction_usage` 옛 줄 청소: 계정 완전 삭제 작업과 같이
- 형태소 검색: 부분 일치로 부족할 때
- 공통 분당 요청 제한(`conventions.md` 120회): 공통 요청 제한을 만들 때
- 실제 Anthropic·Voyage를 부르는 테스트: 인수 테스트는 가짜만 쓴다. 교정 프롬프트 품질은 실제 문장으로 따로 본다
- 문장 이벤트 기록(`events.md`)
- 임베딩 모델을 바꿀 때 다시 임베딩하기: ADR 0025 "재검토 조건"
