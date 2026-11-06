-- highlight·job·event: 내 문장 목록·검색·상세·고치기·연관 있는 문장(MY-01~05, LIB-01·04).
-- 칼럼은 docs/work/2026-11-05-highlight-my-sentences/spec.md "데이터"를 따른다.

-- 검색(MY-02)의 부분 일치 인덱스
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- 내 문장에 더한다. book_id는 null로 더해 세션의 책으로 채운 뒤 NOT NULL(나간 앱·운영 데이터가 없다)
ALTER TABLE highlights ADD COLUMN book_id bigint REFERENCES books (id) ON DELETE CASCADE;
UPDATE highlights h SET book_id = s.book_id FROM reading_sessions s WHERE s.id = h.session_id;
ALTER TABLE highlights ALTER COLUMN book_id SET NOT NULL;
-- 보이는 글(coalesce(edited_text, text))이 바뀔 때마다 +1. 워커는 읽은 버전이 그대로일 때만 임베딩을 쓴다
ALTER TABLE highlights ADD COLUMN text_version int NOT NULL DEFAULT 1;
-- ADR 0025: voyage-3.5-lite, 1024차원. 워커가 쓴다
ALTER TABLE highlights ADD COLUMN embedding vector(1024);
ALTER TABLE highlights ADD COLUMN embedding_model text;
-- 임베딩이 어느 text_version으로 만들어졌나
ALTER TABLE highlights ADD COLUMN embedded_text_version int;

-- 목록(MY-01): 최근 남긴 순
CREATE INDEX ix_highlights_list ON highlights (user_id, created_at DESC, id DESC)
    WHERE review_status = 'confirmed' AND deleted_at IS NULL;
CREATE INDEX ix_highlights_book ON highlights (book_id);
-- 검색(MY-02): 보이는 글의 부분 일치
CREATE INDEX ix_highlights_search ON highlights USING gin ((coalesce(edited_text, text)) gin_trgm_ops);

-- 임베딩 작업(embed_highlight). analyze_photo는 image_id만, embed_highlight는 highlight_id만 가진다
ALTER TABLE processing_jobs ADD COLUMN highlight_id bigint REFERENCES highlights (id) ON DELETE CASCADE;
ALTER TABLE processing_jobs ALTER COLUMN image_id DROP NOT NULL;
ALTER TABLE processing_jobs ADD CONSTRAINT ck_processing_jobs_target CHECK (
    (job_type = 'analyze_photo' AND image_id IS NOT NULL AND highlight_id IS NULL)
    OR (job_type = 'embed_highlight' AND highlight_id IS NOT NULL AND image_id IS NULL));
-- 문장마다 기다리는 임베딩 작업은 하나(고칠 때마다·이벤트를 다시 보낼 때마다 쌓이지 않게)
CREATE UNIQUE INDEX ux_processing_jobs_embed_queued ON processing_jobs (highlight_id)
    WHERE job_type = 'embed_highlight' AND status = 'queued';

-- AI로 고치기 하루 횟수(P-MY-03, highlight). 날짜는 UTC
CREATE TABLE ai_correction_usage (
    user_id    bigint      NOT NULL REFERENCES users (id),
    usage_date date        NOT NULL,
    count      int         NOT NULL,
    updated_at timestamptz NOT NULL,
    PRIMARY KEY (user_id, usage_date)
);

-- Spring Modulith 이벤트 기록(ADR 0013). spring-modulith-events-jdbc 2.1의 schemas/v2/schema-postgresql.sql 그대로
CREATE TABLE IF NOT EXISTS event_publication
(
  id                     UUID NOT NULL,
  listener_id            TEXT NOT NULL,
  event_type             TEXT NOT NULL,
  serialized_event       TEXT NOT NULL,
  publication_date       TIMESTAMP WITH TIME ZONE NOT NULL,
  completion_date        TIMESTAMP WITH TIME ZONE,
  status                 TEXT,
  completion_attempts    INT,
  last_resubmission_date TIMESTAMP WITH TIME ZONE,
  PRIMARY KEY (id)
);
CREATE INDEX IF NOT EXISTS event_publication_serialized_event_hash_idx ON event_publication USING hash(serialized_event);
CREATE INDEX IF NOT EXISTS event_publication_by_completion_date_idx ON event_publication (completion_date);
