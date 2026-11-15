# 데이터 모델

사진은 독서 세션에 속하고, 처리 작업과 추출 문장은 사진에 매달립니다.

```mermaid
erDiagram
  USERS ||--o{ AUTH_PROVIDERS : signs_in_with
  USERS ||--o{ REFRESH_TOKENS : holds
  USERS ||--o{ DEVICES : notifies
  USERS ||--o{ BOOKS : owns
  BOOKS ||--o{ READING_SESSIONS : has
  READING_SESSIONS ||--o{ PAGE_IMAGES : contains
  PAGE_IMAGES ||--o{ PROCESSING_JOBS : triggers
  PAGE_IMAGES ||--o{ PAGE_SENTENCES : splits_into
  PAGE_IMAGES ||--o| REVIEW_DRAFTS : draft_of
  PAGE_IMAGES ||--o{ HIGHLIGHTS : yields
  BOOKS ||--o{ HIGHLIGHTS : collects
  HIGHLIGHTS ||--o{ PROCESSING_JOBS : embedded_by
  USERS ||--o{ AI_CORRECTION_USAGE : counts
  READING_SESSIONS ||--o| ACTION_SUGGESTION_STATES : suggestion_of
  READING_SESSIONS ||--o{ ACTION_ITEMS : suggests
  ACTION_ITEMS ||--o{ ACTION_SOURCES : cites
  HIGHLIGHTS ||--o{ ACTION_SOURCES : source_of
  USERS ||--o{ REVIEWS : gets
  HIGHLIGHTS ||--o{ REVIEWS : reviewed_as
  USERS ||--o{ EVENTS : logs
  USERS ||--o{ USER_AGREEMENTS : agrees
  USERS {
    bigint id PK
    string email "nullable"
    boolean notification_asked
    time review_notify_at
    string time_zone
    boolean review_enabled
    boolean hide_preview
    timestamp deleted_at
  }
  AUTH_PROVIDERS {
    bigint id PK
    bigint user_id FK
    string provider
    string provider_user_id
    string apple_refresh_token "암호화"
  }
  REFRESH_TOKENS {
    bigint id PK
    bigint user_id FK
    string token_hash
    timestamp expires_at
    timestamp revoked_at
    string revoked_reason "rotated·logout·reuse·account_deleted"
  }
  DEVICES {
    string id PK
    bigint user_id FK
    string platform "ios"
    string push_token
    string app_version
  }
  BOOKS {
    bigint id PK
    bigint user_id FK
    string title
    string author
    string title_key
    string author_key
    string status "reading·finished"
    timestamp last_read_at
  }
  READING_SESSIONS {
    bigint id PK
    bigint user_id FK
    bigint book_id FK
    string status
    timestamp started_at
    timestamp ended_at
    string ended_reason
    int photo_count "살아 있는 사진 수"
    timestamp review_completed_at
  }
  PAGE_IMAGES {
    bigint id PK
    string public_id "ph_"
    bigint user_id FK
    bigint session_id FK
    string storage_key
    string content_type
    bigint byte_size
    int shot_order
    int page_number
    string status
    float ocr_confidence
    float blur_score
    jsonb client_ocr
    bigint replaced_by FK
    string idempotency_key "사용자 안에서 유일"
    string request_hash
    timestamp uploaded_at
  }
  PROCESSING_JOBS {
    bigint id PK
    string job_type "analyze_photo·embed_highlight"
    bigint image_id FK "nullable, analyze_photo일 때만"
    bigint highlight_id FK "nullable, embed_highlight일 때만"
    string status
    int attempts "가져갈 때 1 오름, 시도 번호"
    timestamp run_after
    timestamp locked_until
    text last_error
  }
  STORAGE_DELETIONS {
    bigint id PK
    string storage_key
    int attempts
    string last_error "오류 종류만"
  }
  PAGE_SENTENCES {
    bigint id PK
    bigint image_id FK
    int idx
    text raw_text
    string bbox
    int llm_rank
    string llm_prompt_version
    string mark_type "highlighter·underline·null"
    int mark_group "이어 칠한 묶음 번호"
    string mark_detected_by "opencv·llm·null"
  }
  REVIEW_DRAFTS {
    bigint image_id PK
    jsonb selections
    jsonb manual_texts
    boolean skipped
    timestamp updated_at
  }
  HIGHLIGHTS {
    bigint id PK
    string public_id "hl_"
    bigint user_id FK
    bigint session_id FK
    bigint book_id FK
    bigint image_id FK
    int sentence_start_idx
    int sentence_end_idx
    int sentence_count
    text text
    text edited_text
    string edit_method
    string mark_type
    string detected_by
    string review_status "confirmed·dismissed"
    int text_version "보이는 글이 바뀔 때마다 1 오름"
    vector embedding "vector(1024), nullable"
    string embedding_model "nullable"
    int embedded_text_version "nullable"
    timestamp deleted_at
  }
  ACTION_SUGGESTION_STATES {
    bigint session_id PK "FK"
    bigint user_id FK
    string status "none·generating·generated·finished"
    int attempt
    timestamp generating_started_at
    timestamp generated_at
    int regenerations_used
    int llm_calls_used
  }
  ACTION_ITEMS {
    bigint id PK
    string public_id "ac_"
    bigint user_id FK
    bigint session_id FK
    bigint book_id FK
    int slot "1~3"
    string status
    text content
    text original_content
    timestamp saved_at
    timestamp done_at
    timestamp deleted_at
  }
  ACTION_SOURCES {
    bigint action_id FK
    bigint highlight_id FK
    int position "근거 순서"
  }
  REVIEWS {
    bigint id PK
    string public_id UK "rv_"
    bigint user_id FK
    bigint highlight_id FK "null 가능, SET NULL"
    date review_date "사용자 현지 날짜"
    string push_status "pending·sending·sent·no_device·failed"
    int push_attempts
    timestamp push_claimed_at
    timestamp push_sent_at
    timestamp created_at
    timestamp updated_at
  }
  EVENTS {
    uuid event_id PK
    bigint user_id FK
    string name
    jsonb props
    timestamp occurred_at
  }
  IDEMPOTENCY_KEYS {
    bigint user_id PK
    string endpoint PK
    string key PK
    string request_hash
    string status "processing·done"
    jsonb response
    timestamp expires_at
    timestamp created_at
  }
  USER_AGREEMENTS {
    bigint id PK
    bigint user_id FK
    timestamp age_confirmed_at
    string terms_version
    string privacy_version
    string ai_processing_version
    timestamp created_at
  }
  ACCOUNT_DELETION_REASONS {
    bigint id PK
    string code
    text text
    date deleted_on
  }
  AI_CORRECTION_USAGE {
    bigint user_id PK "FK"
    date usage_date PK "UTC"
    int count
    timestamp updated_at
  }
  EVENT_PUBLICATION {
    uuid id PK
    text listener_id
    text event_type
    text serialized_event
    timestamp publication_date
    timestamp completion_date
    text status
    int completion_attempts
    timestamp last_resubmission_date
  }
```

- `PROCESSING_JOBS`를 분리해 두면 재처리 이력과 실패·재시도 횟수를 추적할 수 있습니다. 작업 종류(`job_type`)는 사진 분석과 문장 임베딩 두 가지이고, 임대 시각(`locked_until`)으로 멈춘 작업을 다시 가져갑니다([ADR 0011](../dev/decisions/0011-job-queue-lease.md), 잠정).
- **문장 단위 + 합치기**: OCR 결과를 `PAGE_SENTENCES`에 페이지 내 순서(`idx`)대로 저장하고, 저장한 문장(묶음)인 `HIGHLIGHTS`는 그 목록의 `sentence_start_idx`\~`sentence_end_idx`만 가집니다. 합치기는 끝 번호를 늘리는 것, 나누기는 한 행을 두 행으로 쪼개는 것이라 로직이 단순하고, 같은 사진 안 이어진 문장만 합칠 수 있다는 규칙도 `image_id`와 번호 연속성으로 검증할 수 있습니다.
- 자동 판별이든 직접 고르기든 저장 형태는 같고, 어떻게 골랐는지는 `detected_by`(OpenCV·LLM·사용자)로만 구분합니다.
- **글자 고치기(2026-10-30)**: `text`는 OCR 원문 묶음으로 바꾸지 않고, 사용자가 고친 글자는 `edited_text`에, 어떻게 고쳤는지는 `edit_method`(`manual`·`ai`, 안 고쳤으면 null)에 둡니다. 자동 LLM 교정은 없고, AI 교정은 사용자가 결과를 보고 적용했을 때만 `ai`로 남습니다(MY-05, P-MY-02). 화면과 검색은 `edited_text`가 있으면 그것, 없으면 `text`를 씁니다. 원문을 남겨 두므로 문장 수정률과 AI 교정 적용률을 바로 계산할 수 있고, 추천 문장이 지어낸 것인지는 `PAGE_SENTENCES` 원문과 대조합니다.
- **핵심 문장 추천(2026-10-24)**: LLM은 표시 정보 없이 페이지의 핵심 문장을 순위대로 최대 4개 고르고, `PAGE_SENTENCES.llm_rank`(1\~4, 안 고르면 null)와 `llm_prompt_version`에 남긴다. 화면에 보일 추천 2개는 저장된 순위에서 표시한 문장과 겹치는 것을 빼고 계산한다. 표시한 페이지에서는 `llm_rank`와 표시 결과를 비교해 추천 일치율을 바로 구한다(`experiments.md`). 칼럼 이름은 dev 검토 때 다시 본다.
- `review_status`(확정·해제)로 미리 선택된 문장의 해제 비율과 추천 문장 채택 비율을 계산합니다. 확정 전의 표시 결과는 `HIGHLIGHTS`가 아니라 `PAGE_SENTENCES`의 `mark_type`·`mark_group`에 있습니다(결정 D10). 되짚어 보기 A안을 검증하는 데이터입니다.
- `ACTION_ITEMS`는 출처 묶음과 세션을 함께 가지고, 다시 제안받기 횟수와 LLM 호출 수는 세션마다 `ACTION_SUGGESTION_STATES`의 `regenerations_used`·`llm_calls_used`로 제한합니다.
- `PAGE_IMAGES.ocr_confidence`가 낮으면 되짚어 보기에서 "글자를 잘 읽지 못했어요" 표시를 붙입니다.
- **세션 종료(2026-10-30)**: 자동 종료는 `started_at + 6시간` 기준이고(P-SES-02), `ended_reason`(`user`·`auto`)으로 구분합니다. `review_completed_at`이 있으면 되짚어 보기를 마친 세션이라 사진을 더 받지 않고, 없는 `done` 세션(사진 0장으로 끝남)은 늦게 온 사진을 받으면 `reviewing`으로 돌아갑니다(CAP-05).
- **쪽수**: `PAGE_IMAGES.page_number` 하나만 둡니다. 되짚어 보기·문장 상세에서 고치면 그 사진의 문장 모두에 반영됩니다(CAP-06).
- **계정(2026-10-30)**: `USERS.email`은 비어 있을 수 있고 유일 제약을 두지 않습니다. 계정은 `AUTH_PROVIDERS(provider, provider_user_id)` 유일 키로 찾습니다(P-AUTH-02). `USER_AGREEMENTS`는 나이 확인·약관 버전을 이력으로 쌓습니다(AUTH-04). `ACCOUNT_DELETION_REASONS`는 `user_id` 없이 익명으로 남아 계정 완전 삭제 뒤에도 지워지지 않습니다(SET-05).

* **글자를 못 읽은 사진**: 사용자가 직접 입력한 문장은 `PAGE_SENTENCES`와 연결되지 않으므로 `HIGHLIGHTS.sentence_start_idx`·`sentence_end_idx`를 비워 두고 `text`만 저장하며, `detected_by = 사용자`, `mark_type = 직접 입력`으로 구분합니다. 다시 찍기는 되짚어 보기 안에서 바로 같은 `shot_order` 자리를 교체하고, "나중에 다시 찍기"(대기 상태)는 MVP에서 뺀니다. `ocr_confidence` 분포, 직접 입력·건너뛰기 비율로 이 경로가 얼마나 쓰이는지 확인합니다.
* **API 명세에 맞춰 추가(2026-10-24)**: 계정·인증(`AUTH_PROVIDERS`, `REFRESH_TOKENS`, `DEVICES`), 되짚어 보기 임시 선택(`REVIEW_DRAFTS`), 복습(`REVIEWS`), 수집·멱등(`EVENTS`, `IDEMPOTENCY_KEYS`). 해보기는 제안과 저장을 같은 `ACTION_ITEMS`에 `status`(proposed·todo·done·dismissed·replaced)로 두고, 다시 제안 횟수는 세션 단위(`READING_SESSIONS.regenerations_used`)로 옮겼다. 근거 문장이 여러 개일 수 있어 해보기↔문장은 연결 테이블(`ACTION_SOURCES`)로 둔다. 멱등성 키는 `IDEMPOTENCY_KEYS`로 모았다. 사진 등록만 예외로 `PAGE_IMAGES.idempotency_key`에 둔다(2026-10-30, ADR 0010).
* **공개 ID(2026-11-02)**: 밖으로 내보내는 리소스 테이블은 `public_id`(종류 접두어 + base62 20자, 유일)를 두고, bigint PK는 내보내지 않습니다(`conventions.md` "공통 규칙"의 ID 줄). ERD에는 줄여서 적지 않았습니다. `USERS`는 `V1__init.sql`에서 `public_id`(`us_`), `created_at`, `updated_at`과 함께 만들었습니다.
* **리프레시 토큰(2026-11-02)**: `REFRESH_TOKENS.revoked_reason`으로 폐기 이유를 남깁니다. 갱신에 쓴 토큰(`rotated`)이 다시 오면 탈취로 보고 그 계정의 토큰을 모두 끊고(`reuse`), 로그아웃한 토큰(`logout`)은 다시 와도 탈취로 치지 않습니다(AUTH-02, `work/2026-10-30-auth/spec.md` "서버 규칙"). 토큰 원문은 저장하지 않고 SHA-256(`token_hash`)만 둡니다. `AUTH_PROVIDERS`·`REFRESH_TOKENS`는 `V2__auth.sql`에서 `created_at`(·`updated_at`)과 함께 만들었습니다.
* **기기(2026-11-04)**: `DEVICES.id`는 앱이 처음 설치 때 만든 UUID(소문자로 저장)입니다. 같은 기기를 다른 계정이 등록하면 그 계정으로 옮기고, 행은 언제나 하나입니다(`work/2026-11-04-user-settings/spec.md`). `platform`은 지금 `ios`뿐입니다. `V3__devices.sql`에서 `created_at`·`updated_at`과 함께 만들었습니다.
* **가입 동의(2026-11-04)**: `USER_AGREEMENTS`는 서버 설정의 지금 약관·처리방침 버전으로만 남기고, `age_confirmed_at`은 서버 시각(초 단위)입니다. `GET /me`는 가장 큰 `id`를 봅니다(`(user_id, id)` 인덱스). `V4__user_agreements.sql`에서 만들었습니다. `ai_processing_version`(AI 처리 안내 버전, AUTH-05)은 `V13__user_agreements_ai_processing.sql`에서 더했고, 그 전 행은 비어 있습니다(`work/2026-11-13-user-ai-consent/spec.md`).
* **계정 삭제(2026-11-04)**: 요청 때 `USERS.deleted_at`을 찍고 `email`을 지우며, 그 계정의 `DEVICES`와 `AUTH_PROVIDERS`를 지우고 `REFRESH_TOKENS`를 모두 `account_deleted`로 폐기합니다(한 트랜잭션). `USERS` 행은 남고, 지운 계정은 `deleted_at`으로 찾습니다. 하루(`account-purge-after`) 뒤 user의 예약 작업(하루 한 번 03:00 KST, 지울 차례가 된 계정을 끝까지)이 계정마다 한 트랜잭션에서 그 계정을 가리키는 모든 행(책 삭제 경로로 책·세션·사진·문장·해보기, 그리고 복습, AI 교정 횟수, 멱등성 장부, 리프레시 토큰, 동의 기록)과 `USERS` 행을 지우고, 사진 파일은 `STORAGE_DELETIONS`로 넘깁니다. 7일(P-DATA-01) 안에 끝나지 않은 계정은 ERROR 로그로 알립니다(`work/2026-11-14-user-account-purge/spec.md`). 지운 계정은 부분 인덱스 `ix_users_deleted (deleted_at, id) WHERE deleted_at IS NOT NULL`로 고릅니다(`V14__users_deleted_index.sql`, `work/2026-11-15-user-account-purge-daily/spec.md`). `ACCOUNT_DELETION_REASONS`는 사용자 ID 없이 날짜(UTC)만 둡니다. `V5__account_deletion_reasons.sql`에서 만들었습니다.
* **책(2026-11-04)**: 같은 책은 `title_key`·`author_key`(NFC → 앞뒤 공백 제거 → 소문자, 저자 없음은 `''`)로 가리고, `(user_id, title_key, author_key)` 유일 인덱스가 동시 추가에도 한 권만 남깁니다. `last_read_at`은 독서를 시작할 때 session(`work/2026-11-05-session-reading/spec.md`)이 채우고, 목록은 `coalesce(last_read_at, created_at)` 내림차순·`public_id` 내림차순입니다(`work/2026-11-04-book-library/spec.md`). `V6__book.sql`에서 `public_id`(`bk_`), `created_at`·`updated_at`과 함께 만들었습니다.
* **독서 세션(2026-11-05)**: `READING_SESSIONS`는 `V7__reading_sessions.sql`에서 `public_id`(`se_`), `user_id`, `book_id`, `status`(open·done), `started_at`, `ended_at`, `ended_reason`(user·auto), `created_at`·`updated_at`으로 만들었습니다. 사용자당 열린 세션 하나는 부분 유일 인덱스 `(user_id) WHERE status = 'open'`이 지키고(P-SES-01), 책 상세는 `(book_id, started_at desc) WHERE status <> 'open'`을 씁니다. 시작 후 6시간이 지난 세션은 예약 작업 없이 다음 조회 때 `ended_at = started_at + 6h`, `auto`로 닫습니다(P-SES-02). `last_activity_at`, `review_completed_at`은 그 칸을 쓰는 기능(CAP, review)이 더합니다. 해보기 제안 상태는 세션 표가 아니라 action의 `ACTION_SUGGESTION_STATES`에 둡니다(`work/2026-11-05-session-reading/spec.md`, `work/2026-11-05-action-suggest/spec.md`).
* **되짚어 보기(2026-11-06)**: `V9__review.sql`에서 `READING_SESSIONS.review_completed_at`과 `PAGE_SENTENCES`(`UNIQUE(image_id, idx)`, `mark_detected_by`)·`REVIEW_DRAFTS`·`HIGHLIGHTS`(`public_id` `hl_`, `user_id`, `session_id`, 인덱스 `(session_id)`)·`IDEMPOTENCY_KEYS`(`created_at`)를 만들었습니다. 세 테이블의 `image_id`는 `PAGE_IMAGES`에 `ON DELETE CASCADE`라 사진 행이 지워지면 함께 지워집니다. `embedding`은 내 문장 기능이 더합니다(`work/2026-11-05-review-look-back/spec.md`).
* **해보기(2026-11-06)**: `V10__action.sql`에서 `ACTION_SUGGESTION_STATES`(세션당 한 줄, 선점 `attempt`, `generating_started_at`, 처음 만든 시각 `generated_at`, `regenerations_used`, `llm_calls_used`, 인덱스 `(user_id, generated_at desc) WHERE status = 'generated'`)·`ACTION_ITEMS`(`public_id` `ac_`, `user_id`, `book_id`, `saved_at`, 인덱스 `(user_id, saved_at desc) WHERE status = 'todo' AND deleted_at IS NULL`·`(user_id, done_at desc) WHERE status = 'done' AND deleted_at IS NULL`·`(book_id)`·`(session_id)`)·`ACTION_SOURCES`(`position`, `action_id`·`highlight_id` 모두 `ON DELETE CASCADE`)를 만들었습니다. 책을 지우면 action이 그 세션들의 세 표 행을 지웁니다(`work/2026-11-05-action-suggest/spec.md`).
* **사진 촬영(2026-11-06)**: `V8__photos_and_jobs.sql`에서 `PAGE_IMAGES`·`PROCESSING_JOBS`·`STORAGE_DELETIONS`를 만들고 `READING_SESSIONS.photo_count`를 더했습니다. 사진은 `public_id`(`ph_`)와 `user_id`를 두고, 같은 키는 `(user_id, idempotency_key)`, 한 자리에 살아 있는 사진 하나는 `(session_id, shot_order) WHERE status <> 'replaced'`가 지킵니다. 분석 작업은 사진당 하나(`(image_id) WHERE job_type = 'analyze_photo'`)입니다. 저장소 파일은 지우는 쪽 트랜잭션에서 `STORAGE_DELETIONS`에 넣고 서버 예약 작업이 지웁니다(다시 찍기, 책 삭제). `last_activity_at`은 만들지 않았습니다(`work/2026-11-05-photo-capture/spec.md`).
* **내 문장(2026-11-06)**: `V11__highlight.sql`에서 `HIGHLIGHTS`에 `book_id`(`BOOKS`에 `ON DELETE CASCADE`, 세션의 책으로 채운 뒤 `NOT NULL`)·`text_version`(`NOT NULL DEFAULT 1`)·`embedding`(`vector(1024)`, [ADR 0025](../dev/decisions/0025-embedding-voyage.md), 모델은 [ADR 0034](../dev/decisions/0034-embedding-voyage-4-lite.md)로 `voyage-4-lite`)·`embedding_model`·`embedded_text_version`을 더했습니다. 워커는 읽은 `text_version`이 그대로일 때만 임베딩을 쓰고, 어느 버전으로 만들었는지 `embedded_text_version`에 남깁니다. 인덱스는 목록 `(user_id, created_at desc, id desc) WHERE review_status = 'confirmed' AND deleted_at IS NULL`, `(book_id)`, 검색용 `pg_trgm` GIN `(coalesce(edited_text, text))`입니다. `PROCESSING_JOBS`는 `highlight_id`(`HIGHLIGHTS`에 `ON DELETE CASCADE`)를 더하고 `image_id`를 null 가능으로 풀었으며, CHECK가 `analyze_photo`는 `image_id`만, `embed_highlight`는 `highlight_id`만 갖게 합니다. 문장마다 기다리는 임베딩 작업은 하나(`(highlight_id) WHERE job_type = 'embed_highlight' AND status = 'queued'`)입니다. `AI_CORRECTION_USAGE`는 AI로 고치기의 사용자별 하루(UTC) 횟수로 PK `(user_id, usage_date)`입니다(P-MY-03). `EVENT_PUBLICATION`은 Spring Modulith의 이벤트 기록 표로, `spring-modulith-events-jdbc` 2.1 스키마 그대로입니다(ADR 0013). 기준은 `work/2026-11-05-highlight-my-sentences/spec.md` "데이터"입니다.
* **오늘의 복습(2026-11-07)**: `V12__reminder.sql`에서 `REVIEWS`를 만들었습니다. 되짚어 보기(`review` 모듈)와 다른 표로, `reminder` 모듈이 씁니다. 사용자마다 현지 날짜 하루 한 행(유일 `(user_id, review_date)`)이고, `highlight_id`가 null이면 그날은 복습이 없습니다(후보 없음, 또는 책을 지워 문장이 지워짐, `HIGHLIGHTS`에 `ON DELETE SET NULL`). `user_id`는 `USERS`에 `ON DELETE CASCADE`입니다. 푸시는 `push_status`를 `pending → sending`으로 선점한 뒤 보내고(ADR 0026), `push_attempts`는 선점 횟수입니다. 문장 글은 두지 않습니다. 인덱스는 `(highlight_id, review_date desc)`입니다. 기준은 `work/2026-11-06-reminder-daily-review/spec.md` "데이터"입니다.
* **결정 반영(2026-10-30)**
  * 애플 로그인: 로그인 때 받은 코드를 바로 교환해 `AUTH_PROVIDERS.apple_refresh_token`(암호화)으로 저장하고, 계정 삭제 때 해지에 씁니다(D01). 계정 삭제를 요청하면 `AUTH_PROVIDERS` 행과 `USERS.email`은 바로 지웁니다(D02).
  * `USERS.review_enabled`의 처음 값은 `false`입니다(D04).
  * 멱등성: `IDEMPOTENCY_KEYS`는 (사용자, 엔드포인트, 키)가 기본 키이고 처리 상태와 요청 해시를 둡니다. 사진 등록의 키는 `PAGE_IMAGES.idempotency_key`에 둡니다([ADR 0010](../dev/decisions/0010-idempotency.md)).
  * 썸네일은 저장하지 않습니다. 앱이 만듭니다(D11).
  * 다시 찍기: 이전 사진은 `PAGE_IMAGES.status = replaced`와 `replaced_by`로 남기고, 그 사진의 `PAGE_SENTENCES`·`REVIEW_DRAFTS`는 지웁니다(D12).
  * 문장 삭제는 `HIGHLIGHTS.deleted_at`(소프트 삭제)이고, 계정 삭제 때 실제로 지웁니다(D17).
  * 해보기 제안: `ACTION_SUGGESTION_STATES`의 조건부 선점·`attempt`와 `ACTION_ITEMS.slot` + `(session_id, slot) WHERE status = 'proposed'` 부분 유니크 인덱스([ADR 0014](../dev/decisions/0014-action-suggestion-concurrency.md)). 제안과 해보기는 같은 행이라 공개 ID도 하나(`ac_`)입니다(D15).
  * 이벤트 발행 기록 표(`event_publication`)는 Spring Modulith가 쓰는 표로, 되짚어 보기 완료 이벤트에 씁니다([ADR 0013](../dev/decisions/0013-review-complete-transaction.md)).
