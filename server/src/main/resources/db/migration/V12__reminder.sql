-- reminder: 오늘의 복습 문장과 복습 푸시(RVW-01~04).
-- 칼럼은 docs/work/2026-11-06-reminder-daily-review/spec.md "데이터"를 따른다. 문장 글은 두지 않는다(보낼 때 문장에서 읽는다).

CREATE TABLE reviews (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- 밖으로 내보내는 ID(rv_ + 임의 문자열)
    public_id       text        NOT NULL UNIQUE,
    -- 사용자 행을 완전히 지우면 복습 기록도 함께 지운다(P-DATA-01)
    user_id         bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    -- null이면 그날은 복습이 없다(후보 없음, 또는 책을 지워 문장이 지워짐). 행은 남아 그날 다시 고르지 않는다
    highlight_id    bigint      REFERENCES highlights (id) ON DELETE SET NULL,
    -- 행을 만들 때 사용자 시간대로 본 날짜
    review_date     date        NOT NULL,
    push_status     text        NOT NULL DEFAULT 'pending'
        CHECK (push_status IN ('pending', 'sending', 'sent', 'no_device', 'failed')),
    push_attempts   int         NOT NULL DEFAULT 0,
    push_claimed_at timestamptz,
    push_sent_at    timestamptz,
    created_at      timestamptz NOT NULL,
    updated_at      timestamptz NOT NULL
);

-- 사용자마다 하루 한 행. 작업과 GET /library가 겹쳐도 하나(INSERT … ON CONFLICT DO NOTHING)
CREATE UNIQUE INDEX ux_reviews_user_date ON reviews (user_id, review_date);
-- 고를 때 문장별 마지막으로 뽑힌 날을 찾는다
CREATE INDEX ix_reviews_highlight_date ON reviews (highlight_id, review_date DESC);
