-- 0단계 뼈대: pgvector 확장과 users만 만든다. 나머지 테이블은 각 기능 작업 때 새 버전 파일로 더한다.
-- 칼럼은 docs/dev/data-model.md USERS를 따른다.

CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE users (
    id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- 밖으로 내보내는 ID(us_ + 임의 문자열). PK는 내보내지 않는다
    public_id          text        NOT NULL UNIQUE,
    -- 공급자가 주지 않을 수 있고, 유일 제약을 두지 않는다(계정은 auth_providers로 찾는다)
    email              text,
    notification_asked boolean     NOT NULL DEFAULT false,
    review_enabled     boolean     NOT NULL DEFAULT false, -- D04
    review_notify_at   time,
    -- 기본값은 정하지 않았다. auth·settings 작업 때 정한다
    time_zone          text,
    hide_preview       boolean     NOT NULL DEFAULT false,
    created_at         timestamptz NOT NULL,
    updated_at         timestamptz NOT NULL,
    deleted_at         timestamptz
);
