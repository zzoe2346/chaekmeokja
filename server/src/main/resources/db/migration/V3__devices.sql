-- user: 푸시를 받을 기기(RVW-01 등록, SET-04 해제). 칼럼은 docs/common/data-model.md DEVICES를 따른다.

CREATE TABLE devices (
    -- 앱이 처음 설치 때 만든 UUID(소문자로 맞춰 둔다). 같은 기기는 계정을 바꿔 로그인해도 한 행이다
    id          text        PRIMARY KEY,
    user_id     bigint      NOT NULL REFERENCES users (id),
    platform    text        NOT NULL, -- ios
    push_token  text        NOT NULL,
    app_version text        NOT NULL,
    created_at  timestamptz NOT NULL,
    updated_at  timestamptz NOT NULL
);

-- reminder가 사용자의 기기를 찾고, 계정 삭제 때 그 계정의 기기를 지운다
CREATE INDEX ix_devices_user ON devices (user_id);
