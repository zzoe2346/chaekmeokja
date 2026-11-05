-- session: 독서 세션(SES-01~04). 칼럼은 docs/common/data-model.md READING_SESSIONS를 따른다.
-- last_activity_at, review_completed_at, regenerations_used, suggestion_status는 그 칸을 쓰는 기능(CAP, review, action)이 더한다.

CREATE TABLE reading_sessions (
    id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- 밖으로 내보내는 ID(se_ + 임의 문자열)
    public_id    text        NOT NULL UNIQUE,
    user_id      bigint      NOT NULL REFERENCES users (id),
    book_id      bigint      NOT NULL REFERENCES books (id),
    status       text        NOT NULL, -- open · done (reviewing은 CAP)
    started_at   timestamptz NOT NULL,
    -- 열려 있으면 null
    ended_at     timestamptz,
    ended_reason text,                 -- user · auto, 열려 있으면 null
    created_at   timestamptz NOT NULL,
    updated_at   timestamptz NOT NULL
);

-- 사용자당 열린 세션은 하나(P-SES-01). 동시에 시작해도 이 인덱스가 하나만 넣는다
CREATE UNIQUE INDEX ux_reading_sessions_user_open ON reading_sessions (user_id) WHERE status = 'open';
-- 책 상세의 끝난 세션(최근 순, LIB-04)
CREATE INDEX ix_reading_sessions_book_ended ON reading_sessions (book_id, started_at DESC) WHERE status <> 'open';
