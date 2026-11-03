-- user: 나이 확인·약관 고지 기록(AUTH-04). 덮어쓰지 않고 쌓는다. 칼럼은 docs/common/data-model.md USER_AGREEMENTS를 따른다.

CREATE TABLE user_agreements (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id          bigint      NOT NULL REFERENCES users (id),
    age_confirmed_at timestamptz NOT NULL, -- 서버 시각, 초 단위
    terms_version    text        NOT NULL,
    privacy_version  text        NOT NULL,
    created_at       timestamptz NOT NULL
);

-- GET /me는 그 사용자의 가장 최근 기록(가장 큰 id)을 본다
CREATE INDEX ix_user_agreements_user ON user_agreements (user_id, id);
