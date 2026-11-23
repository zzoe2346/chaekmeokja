-- review·highlight·event: 되짚어 보기 조회·임시 저장·완료(REV-01~14, CAP-05).
-- 칼럼은 docs/work/2026-11-05-review-look-back/spec.md "데이터"를 따른다.

-- 되짚어 보기를 마친 시각. 사진 없이 끝난 done과 마친 done을 가른다(CAP-05 SESSION_CLOSED)
ALTER TABLE reading_sessions ADD COLUMN review_completed_at timestamptz;

-- 페이지 문장(review 소유, 워커가 쓴다, ADR 0012)
CREATE TABLE page_sentences (
    id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    image_id           bigint      NOT NULL REFERENCES page_images (id) ON DELETE CASCADE,
    -- 0부터
    idx                int         NOT NULL,
    raw_text           text        NOT NULL,
    bbox               jsonb,
    -- 1~4, 추천 순위
    llm_rank           int,
    llm_prompt_version text,
    -- highlighter · underline. 표시가 없으면 아래 둘과 함께 null
    mark_type          text,
    mark_group         int,
    -- opencv · llm
    mark_detected_by   text,
    created_at         timestamptz NOT NULL,
    UNIQUE (image_id, idx)
);

-- 사진 한 장의 임시 저장(review)
CREATE TABLE review_drafts (
    image_id     bigint      PRIMARY KEY REFERENCES page_images (id) ON DELETE CASCADE,
    -- [{ "start": 0, "end": 1 }, ...]
    selections   jsonb       NOT NULL,
    -- ["...", ...]
    manual_texts jsonb       NOT NULL,
    skipped      boolean     NOT NULL,
    updated_at   timestamptz NOT NULL
);

-- 내 문장(highlight 소유). 되짚어 보기 완료가 만든다
CREATE TABLE highlights (
    id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- 밖으로 내보내는 ID(hl_ + 임의 문자열)
    public_id          text        NOT NULL UNIQUE,
    user_id            bigint      NOT NULL REFERENCES users (id),
    session_id         bigint      NOT NULL REFERENCES reading_sessions (id),
    image_id           bigint      NOT NULL REFERENCES page_images (id) ON DELETE CASCADE,
    -- 직접 입력이면 null
    sentence_start_idx int,
    sentence_end_idx   int,
    sentence_count     int         NOT NULL,
    text               text        NOT NULL,
    -- MY-05가 쓴다
    edited_text        text,
    edit_method        text,
    -- highlighter · underline · none · manual
    mark_type          text        NOT NULL,
    -- opencv · llm · user
    detected_by        text        NOT NULL,
    -- confirmed · dismissed
    review_status      text        NOT NULL,
    deleted_at         timestamptz,
    created_at         timestamptz NOT NULL,
    updated_at         timestamptz NOT NULL
);

CREATE INDEX ix_highlights_session ON highlights (session_id);

-- 멱등성 장부(event, ADR 0010)
CREATE TABLE idempotency_keys (
    user_id      bigint      NOT NULL REFERENCES users (id),
    endpoint     text        NOT NULL,
    key          text        NOT NULL,
    request_hash text        NOT NULL,
    -- processing · done
    status       text        NOT NULL,
    response     jsonb,
    expires_at   timestamptz NOT NULL,
    created_at   timestamptz NOT NULL,
    PRIMARY KEY (user_id, endpoint, key)
);
-- 시험
