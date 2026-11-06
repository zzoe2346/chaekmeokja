-- action: 해보기 제안·저장·목록(ACT-01~07, MY-06~09).
-- 칼럼은 docs/work/2026-11-05-action-suggest/spec.md "데이터"를 따른다. 제안 동시성은 ADR 0014.

-- 세션 하나의 제안 상태(action 소유)
CREATE TABLE action_suggestion_states (
    session_id            bigint      PRIMARY KEY REFERENCES reading_sessions (id),
    user_id               bigint      NOT NULL REFERENCES users (id),
    -- none · generating · generated · finished
    status                text        NOT NULL,
    -- 선점마다 +1. 저장은 자기 번호일 때만(R3)
    attempt               int         NOT NULL DEFAULT 0,
    generating_started_at timestamptz,
    -- 처음 generated가 된 시각(서재 pending 순서)
    generated_at          timestamptz,
    regenerations_used    int         NOT NULL DEFAULT 0,
    -- 실제 LLM 호출 수(실패 포함, P-ACT-04)
    llm_calls_used        int         NOT NULL DEFAULT 0,
    created_at            timestamptz NOT NULL,
    updated_at            timestamptz NOT NULL
);
CREATE INDEX ix_action_states_pending ON action_suggestion_states (user_id, generated_at DESC)
    WHERE status = 'generated';

-- 제안과 저장한 해보기(action 소유)
CREATE TABLE action_items (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- 밖으로 내보내는 ID(ac_ + 임의 문자열)
    public_id        text        NOT NULL UNIQUE,
    user_id          bigint      NOT NULL REFERENCES users (id),
    session_id       bigint      NOT NULL REFERENCES reading_sessions (id),
    -- 세션의 책 ID 값
    book_id          bigint      NOT NULL REFERENCES books (id),
    -- 1~3
    slot             int         NOT NULL CHECK (slot BETWEEN 1 AND 3),
    -- proposed · todo · done · dismissed · replaced
    status           text        NOT NULL,
    content          text        NOT NULL,
    -- LLM 문구 그대로
    original_content text        NOT NULL,
    saved_at         timestamptz,
    done_at          timestamptz,
    deleted_at       timestamptz,
    created_at       timestamptz NOT NULL,
    updated_at       timestamptz NOT NULL
);
-- 안전망: 세션당 proposed는 자리 하나에 하나(ADR 0014)
CREATE UNIQUE INDEX ux_action_items_proposed_slot ON action_items (session_id, slot) WHERE status = 'proposed';
CREATE INDEX ix_action_items_todo ON action_items (user_id, saved_at DESC) WHERE status = 'todo' AND deleted_at IS NULL;
CREATE INDEX ix_action_items_done ON action_items (user_id, done_at DESC) WHERE status = 'done' AND deleted_at IS NULL;
CREATE INDEX ix_action_items_book ON action_items (book_id);
CREATE INDEX ix_action_items_session ON action_items (session_id);

-- 해보기의 근거 문장(action 소유)
CREATE TABLE action_sources (
    action_id    bigint NOT NULL REFERENCES action_items (id) ON DELETE CASCADE,
    highlight_id bigint NOT NULL REFERENCES highlights (id) ON DELETE CASCADE,
    -- 근거 순서(세션의 문장 순서)
    position     int    NOT NULL,
    PRIMARY KEY (action_id, highlight_id)
);
CREATE INDEX ix_action_sources_highlight ON action_sources (highlight_id);
