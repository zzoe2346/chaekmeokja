-- 나이 확인·약관 고지 기록(AUTH-04). 덮어쓰지 않고 이력으로 쌓는다. GET /me는 가장 최근 것을 보여 준다
CREATE TABLE user_agreements (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id          bigint      NOT NULL REFERENCES users (id),
    age_confirmed_at timestamptz NOT NULL, -- 서버 시각, 초 단위
    terms_version    text        NOT NULL,
    privacy_version  text        NOT NULL,
    created_at       timestamptz NOT NULL
);

CREATE INDEX ix_user_agreements_user_latest ON user_agreements (user_id, id DESC);
