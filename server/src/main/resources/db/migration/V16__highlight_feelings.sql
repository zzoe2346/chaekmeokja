-- highlight: 문장 감상(울림·감정·한 줄 감상, SEO-206). 문장 하나에 한 행. 세 칸이 모두 비면 행을 지운다.
-- 감상 글(memo)은 문장 본문과 같은 급이다. 로그·이벤트에 남기지 않는다.

CREATE TABLE highlight_feelings (
    -- 책을 지워 문장 행이 지워지면 감상도 함께 지운다
    highlight_id bigint      PRIMARY KEY REFERENCES highlights (id) ON DELETE CASCADE,
    -- 계정 완전 삭제(P-DATA-01)가 사용자 기준으로 지운다
    user_id      bigint      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    -- 울림 1~5. null이면 고르지 않음
    rating       smallint    CHECK (rating BETWEEN 1 AND 5),
    -- 감정 키(comfort, insight, …). 키 목록은 서버 코드(FeelingEmotion)가 검사한다. 키를 더할 때 마이그레이션이 없게 CHECK를 두지 않는다
    emotions     text[]      NOT NULL DEFAULT '{}',
    memo         text        NOT NULL DEFAULT '',
    created_at   timestamptz NOT NULL,
    updated_at   timestamptz NOT NULL
);

CREATE INDEX ix_highlight_feelings_user ON highlight_feelings (user_id);
